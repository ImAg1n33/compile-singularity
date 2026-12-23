extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

const BASE_ENEMY_SCENE: PackedScene = preload("res://scenes/enemies/BaseEnemy.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/enemies/Boss.tscn")
const ENEMY_BRUTE_DATA: EnemyData = preload("res://resources/enemies/enemy_brute.tres")
const ENEMY_TRACER_DATA: EnemyData = preload("res://resources/enemies/enemy_tracer.tres")
const ENEMY_WORM_DATA: EnemyData = preload("res://resources/enemies/enemy_worm.tres")

const SPAWN_TELEGRAPH_TIME: float = 0.45
const INITIAL_DELAY: float = 0.6
const EARLY_PHASE_DURATION: float = 15.0
const EARLY_SPAWN_INTERVAL: float = 1.6
const EARLY_MAX_ENEMIES: int = 12
const MIN_SPAWN_DIST: float = 280.0
const MAX_BOSS_ESCORTS: int = 18
const BOSS_SPAWN_POS: Vector2 = Vector2(0.0, -290.0)
const BOSS_SAFE_ENTRY_DIST: float = 280.0
const LATE_WAVE_END_MARGIN: float = 1.5
const LATE_EVENT_MIN_SEPARATION: float = 0.35

var wave_index: int = 1
var wave_duration: float = 35.0
var wave_time_remaining: float = 35.0
var wave_elapsed: float = 0.0
var wave_max_enemies: int = 25
var active_port: PortNodeData = null
var total_spawned_this_wave: int = 0
var wave_spawn_stats: Dictionary = {}

var _spawn_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _timer: float = INITIAL_DELAY
var _pending_spawns: Array[Dictionary] = []
var _elite_spawn_times: Array[float] = []
var _deferred_elites: Array[EnemyData] = []
var _late_events: Array[Dictionary] = []
var _regular_schedule: Array[Dictionary] = []
var _active_corridor_angle: float = 0.0
var _active_corridor_half_width: float = 0.0
var _active_corridor_until: float = -1.0
var _wave_active: bool = false
var _is_boss_wave: bool = false
var _hud_tick_timer: float = 0.0
var _player_ref: Node2D = null
var _enemies_container: Node = null


func _ready() -> void:
	add_to_group(&"spawner")
	_spawn_rng.randomize()
	_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	_enemies_container = get_tree().get_first_node_in_group(&"enemies_container")


func set_spawn_seed(p_seed: int) -> void:
	_spawn_rng.seed = p_seed


func start_wave(p_wave_index: int, p_port: PortNodeData) -> void:
	wave_index = p_wave_index
	var cfg: Dictionary = GameState.get_wave_config(wave_index)
	_is_boss_wave = bool(cfg.get("is_boss", false))
	active_port = p_port if p_port != null else (GameState.make_boss_port() if _is_boss_wave else GameState.make_balanced_port("均衡端口 · W%d" % p_wave_index, "安全"))
	GameState.current_wave = wave_index
	GameState.active_port = active_port

	wave_duration = float(cfg["duration"])
	wave_time_remaining = wave_duration
	wave_elapsed = 0.0
	wave_max_enemies = int(cfg["max_enemies"])
	total_spawned_this_wave = 0
	wave_spawn_stats = {
		"planned_regular": 0,
		"planned_event": 0,
		"planned_elites": 0,
		"queued_regular": 0,
		"queued_event": 0,
		"queued_elites": 0,
		"spawned_regular": 0,
		"spawned_event": 0,
		"spawned_elites": 0,
		"skipped_cap": 0,
		"skipped_no_pos": 0,
		"cancelled_wave_end": 0,
	}
	_pending_spawns.clear()
	_elite_spawn_times.clear()
	_deferred_elites.clear()
	_late_events.clear()
	_regular_schedule.clear()
	_active_corridor_until = -1.0
	_timer = INITIAL_DELAY if wave_index == 1 else 0.7
	_wave_active = true
	_hud_tick_timer = 0.0

	if _is_boss_wave:
		_spawn_boss()
		SignalBus.wave_started.emit(wave_index, 0.0, active_port.port_name)
		SignalBus.wave_time_updated.emit(wave_index, 0.0, wave_max_enemies)
		return

	# 计算精英刷新时间点（Wave 3 起出现，高危悬赏额外 +2）
	var total_elites: int = int(cfg["base_elites"]) + active_port.extra_elites
	if active_port.affix_id == &"high_bounty":
		total_elites = maxi(total_elites, 2)
	wave_spawn_stats["planned_elites"] = total_elites
	var use_c_plan: bool = GameState.enable_late_wave_bursts and (wave_index == 4 or wave_index == 5)
	var max_elite_t: float = wave_duration - LATE_WAVE_END_MARGIN if use_c_plan else wave_duration * 0.85
	for i in range(total_elites):
		var frac: float = (float(i) + 1.0) / (float(total_elites) + 1.0)
		_elite_spawn_times.append(minf(wave_duration * clampf(frac, 0.2, 0.85), max_elite_t))

	if use_c_plan:
		_build_late_wave_c_plan(wave_index)

	SignalBus.wave_started.emit(wave_index, wave_duration, active_port.port_name)
	SignalBus.wave_time_updated.emit(wave_index, wave_time_remaining, wave_max_enemies)


func _build_late_wave_c_plan(w_idx: int) -> void:
	var seg_defs: Array[Dictionary] = []
	var base_regular: int = 0
	var event_total: int = 0

	if w_idx == 4:
		_late_events = [
			{"time": 12.5, "kind": &"pincer_2", "per_dir": 4},
			{"time": 15.5, "kind": &"pincer_2", "per_dir": 4},
			{"time": 32.5, "kind": &"focus_push", "count": 7},
			{"time": 36.0, "kind": &"focus_push", "count": 7},
		]
		event_total = 30
		base_regular = 134
		seg_defs = [
			{"s": 0.6, "e": 12.0, "c": 32},
			{"s": 12.0, "e": 18.0, "c": 8},
			{"s": 18.0, "e": 32.0, "c": 40},
			{"s": 32.0, "e": 40.0, "c": 16},
			{"s": 40.0, "e": 44.0, "c": 7},
			{"s": 44.0, "e": 51.0, "c": 22},
			{"s": 51.0, "e": 53.5, "c": 9},
		]
	elif w_idx == 5:
		_late_events = [
			{"time": 12.5, "kind": &"pincer_3", "per_dir": 3},
			{"time": 16.0, "kind": &"pincer_3", "per_dir": 3},
			{"time": 28.5, "kind": &"combo_line", "per_side": 4},
			{"time": 32.0, "kind": &"combo_line", "per_side": 4},
			{"time": 44.0, "kind": &"pincer_3", "per_dir": 3},
			{"time": 48.0, "kind": &"pincer_3", "per_dir": 3},
			{"time": 52.0, "kind": &"pincer_3", "per_dir": 3},
		]
		event_total = 61
		base_regular = 142
		seg_defs = [
			{"s": 0.6, "e": 12.0, "c": 37},
			{"s": 12.0, "e": 20.0, "c": 14},
			{"s": 20.0, "e": 28.0, "c": 25},
			{"s": 28.0, "e": 36.0, "c": 15},
			{"s": 36.0, "e": 43.0, "c": 11},
			{"s": 43.0, "e": 56.0, "c": 31},
			{"s": 56.0, "e": 58.5, "c": 9},
		]
	else:
		return

	# 按端口倍率缩放常规计划总量（仅按差值分配至各常规段，避免同时缩短间隔二次放大）
	var rate_mult: float = active_port.spawn_rate_mult if active_port != null else 1.0
	var base_normal_total: int = base_regular + event_total
	var target_normal_total: int = maxi(int(roundf(float(base_normal_total) * rate_mult)), event_total)
	var target_regular_total: int = target_normal_total - event_total

	var scaled_counts: Array[int] = []
	var frac_remainders: Array[Dictionary] = []
	var assigned: int = 0
	for i in range(seg_defs.size()):
		var raw_f: float = float(seg_defs[i]["c"]) * (float(target_regular_total) / maxf(float(base_regular), 1.0))
		var base_i: int = int(floorf(raw_f))
		scaled_counts.append(base_i)
		assigned += base_i
		frac_remainders.append({"idx": i, "rem": raw_f - float(base_i)})
	frac_remainders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["rem"]) > float(b["rem"])
	)
	var rem_to_add: int = target_regular_total - assigned
	for k in range(rem_to_add):
		var target_idx: int = int(frac_remainders[k % frac_remainders.size()]["idx"])
		scaled_counts[target_idx] += 1

	var event_times: Array[float] = []
	for ev in _late_events:
		event_times.append(float(ev["time"]))

	var max_spawn_t: float = wave_duration - LATE_WAVE_END_MARGIN
	_regular_schedule.clear()
	for i in range(seg_defs.size()):
		var seg_cnt: int = scaled_counts[i]
		if seg_cnt <= 0:
			continue
		var s_t: float = float(seg_defs[i]["s"])
		var e_t: float = minf(float(seg_defs[i]["e"]), max_spawn_t)
		var span: float = maxf(e_t - s_t, 0.4)
		# 每批约 2~4 只，保证持续供怪不断档
		var batch_num: int = clampi(int(roundf(float(seg_cnt) / 3.0)), 1, seg_cnt)
		if seg_cnt >= 6 and span >= 2.0:
			batch_num = maxi(batch_num, 2)
		var base_b: int = seg_cnt / batch_num
		var extra_b: int = seg_cnt % batch_num
		for b_i in range(batch_num):
			var b_cnt: int = base_b + (1 if b_i < extra_b else 0)
			if b_cnt <= 0:
				continue
			var frac_b: float = (float(b_i) + 0.5) / float(batch_num)
			var t_b: float = clampf(s_t + span * frac_b, 0.45, max_spawn_t)
			t_b = _nudge_away_from_events(t_b, event_times, 0.45, max_spawn_t)
			_regular_schedule.append({"time": t_b, "count": b_cnt})

	_regular_schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["time"]) < float(b["time"])
	)
	wave_spawn_stats["planned_regular"] = target_regular_total
	wave_spawn_stats["planned_event"] = event_total


func _nudge_away_from_events(t_cand: float, event_times: Array[float], min_t: float, max_t: float) -> float:
	var best_t: float = t_cand
	for pass_i in range(2):
		for ev_t in event_times:
			if absf(best_t - ev_t) < LATE_EVENT_MIN_SEPARATION:
				var after_t: float = ev_t + LATE_EVENT_MIN_SEPARATION + 0.02
				var before_t: float = ev_t - LATE_EVENT_MIN_SEPARATION - 0.02
				if best_t >= ev_t and after_t <= max_t:
					best_t = after_t
				elif before_t >= min_t:
					best_t = before_t
				elif after_t <= max_t:
					best_t = after_t
	return clampf(best_t, min_t, max_t)


func stop_wave() -> void:
	_wave_active = false
	_is_boss_wave = false
	_pending_spawns.clear()
	_elite_spawn_times.clear()
	_deferred_elites.clear()
	_late_events.clear()
	_regular_schedule.clear()
	_active_corridor_until = -1.0
	queue_redraw()


func _spawn_boss() -> void:
	if _enemies_container == null or not is_instance_valid(_enemies_container):
		_enemies_container = get_tree().get_first_node_in_group(&"enemies_container")
	if _enemies_container == null:
		return
	var boss_world_pos: Vector2 = BOSS_SPAWN_POS
	var boss: Node2D = BOSS_SCENE.instantiate() as Node2D
	# 强制原点安全：先设置位置再 add_child()
	if _enemies_container is Node2D:
		boss.position = (_enemies_container as Node2D).to_local(boss_world_pos)
	else:
		boss.position = boss_world_pos
	_enemies_container.add_child(boss)


func spawn_escort_squad(safe_half: Vector2) -> void:
	if GameState.is_game_over or GameState.is_victory or GameState.is_intermission:
		return
	var escort_count: int = 0
	for n in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(n) and not n.is_in_group(&"boss"):
			escort_count += 1
	escort_count += _pending_spawns.size()
	if escort_count >= MAX_BOSS_ESCORTS:
		return

	var squad: Array[EnemyData] = [ENEMY_BRUTE_DATA, ENEMY_TRACER_DATA, ENEMY_WORM_DATA]
	for data in squad:
		if escort_count >= MAX_BOSS_ESCORTS:
			break
		var pos: Vector2 = _pick_spawn_position_in_bounds(safe_half)
		_pending_spawns.append({
			"pos": pos,
			"data": data,
			"elite": false,
			"time": SPAWN_TELEGRAPH_TIME,
		})
		escort_count += 1


func _process(delta: float) -> void:
	if not _wave_active or GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		return

	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	if _enemies_container == null or not is_instance_valid(_enemies_container):
		_enemies_container = get_tree().get_first_node_in_group(&"enemies_container")

	wave_elapsed += delta
	if _is_boss_wave:
		# Boss 波无倒计时，仅处理护卫预警刷出
		for i in range(_pending_spawns.size() - 1, -1, -1):
			var entry_b: Dictionary = _pending_spawns[i]
			var rem_b: float = float(entry_b["time"]) - delta
			entry_b["time"] = rem_b
			if rem_b <= 0.0:
				_spawn_enemy_immediate(entry_b["pos"], entry_b["data"], bool(entry_b.get("elite", false)))
				_pending_spawns.remove_at(i)
		queue_redraw()
		return

	wave_time_remaining = maxf(wave_duration - wave_elapsed, 0.0)

	_hud_tick_timer -= delta
	if _hud_tick_timer <= 0.0:
		_hud_tick_timer = 0.1
		SignalBus.wave_time_updated.emit(wave_index, wave_time_remaining, wave_max_enemies)

	# 刷新到时间的预警敌人
	for i in range(_pending_spawns.size() - 1, -1, -1):
		var entry: Dictionary = _pending_spawns[i]
		var rem: float = float(entry["time"]) - delta
		entry["time"] = rem
		if rem <= 0.0:
			_spawn_enemy_immediate(entry["pos"], entry["data"], bool(entry.get("elite", false)), StringName(entry.get("source", &"regular")))
			_pending_spawns.remove_at(i)

	# 精英刷怪时间点（满额时进入延迟队列，不丢精英也不超上限）
	for i in range(_elite_spawn_times.size() - 1, -1, -1):
		if wave_elapsed >= _elite_spawn_times[i]:
			_elite_spawn_times.remove_at(i)
			_deferred_elites.append(_pick_enemy_data_by_port())

	while not _deferred_elites.is_empty():
		var cur_total_e: int = get_tree().get_nodes_in_group(&"enemies").size() + _pending_spawns.size()
		if cur_total_e >= wave_max_enemies:
			break
		var e_data: EnemyData = _deferred_elites.pop_front()
		_queue_spawn_with_source(e_data, true, &"elite")

	# W4 / W5 结构化集中事件（候选节奏 C）
	if GameState.enable_late_wave_bursts and (wave_index == 4 or wave_index == 5):
		for i in range(_late_events.size() - 1, -1, -1):
			var ev: Dictionary = _late_events[i]
			if wave_elapsed >= float(ev["time"]):
				_late_events.remove_at(i)
				var before := _pending_spawns.size()
				_trigger_late_event(ev)
				if _pending_spawns.size() > before:
					SignalBus.formation_queued.emit(wave_index, ev["kind"], wave_elapsed)

	queue_redraw()

	# 波次结束判定（Wave 5 清除后进入补丁选择 + 最终 Boss 端口确认）
	if wave_time_remaining <= 0.0001:
		var cancelled: int = _pending_spawns.size() + _deferred_elites.size() + _elite_spawn_times.size() + _late_events.size()
		for r_entry in _regular_schedule:
			cancelled += int(r_entry["count"])
		wave_spawn_stats["cancelled_wave_end"] = int(wave_spawn_stats.get("cancelled_wave_end", 0)) + cancelled
		_wave_active = false
		_pending_spawns.clear()
		_elite_spawn_times.clear()
		_deferred_elites.clear()
		_late_events.clear()
		_regular_schedule.clear()
		_active_corridor_until = -1.0
		if active_port != null and active_port.affix_id == &"high_bounty":
			GameState.next_patch_choice_count = 4
		else:
			GameState.next_patch_choice_count = 3
		AudioManager.play_sfx(&"wave_clear", 1.0, -3.0)
		SignalBus.wave_cleared.emit(wave_index)
		return

	# 候选节奏 C：按 7 段预排程驱动常规刷新（严格与事件隔离 >= 0.35s、波末留白 >= 1.5s）
	if GameState.enable_late_wave_bursts and (wave_index == 4 or wave_index == 5):
		while not _regular_schedule.is_empty() and wave_elapsed >= float(_regular_schedule[0]["time"]):
			var batch_entry: Dictionary = _regular_schedule.pop_front()
			var count_alive_c: int = get_tree().get_nodes_in_group(&"enemies").size() + _pending_spawns.size()
			var reserved_elites_c: int = _elite_spawn_times.size() + _deferred_elites.size()
			var allowed_c: int = maxi((wave_max_enemies - reserved_elites_c) - count_alive_c, 0)
			var req_c: int = int(batch_entry["count"])
			var actual_c: int = mini(req_c, allowed_c)
			if actual_c < req_c:
				wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + (req_c - actual_c)
			for i in range(actual_c):
				var pos_c: Vector2 = _pick_spawn_position_avoiding_corridor()
				_queue_spawn_at(pos_c, _pick_enemy_data_by_port(), false, &"regular")
		return

	_timer -= delta
	if _timer <= 0.0 and wave_time_remaining > SPAWN_TELEGRAPH_TIME + 0.02:
		var count_alive: int = get_tree().get_nodes_in_group(&"enemies").size() + _pending_spawns.size()
		var reserved_elites: int = _elite_spawn_times.size() + _deferred_elites.size()
		var rate_mult: float = active_port.spawn_rate_mult if active_port != null else 1.0

		if wave_index == 1 and wave_elapsed < EARLY_PHASE_DURATION:
			# 严格保留 M1：Wave 1 前 15 秒平缓刷怪（每 1.6s 刷 1 只，上限 12）
			if count_alive < mini(EARLY_MAX_ENEMIES, wave_max_enemies):
				_queue_spawn(_pick_enemy_data_by_port(), false)
			_timer = EARLY_SPAWN_INTERVAL
		else:
			var ramp: float = clampf(float(wave_index - 1) * 0.22 + (wave_elapsed / maxf(wave_duration, 1.0)) * 0.3, 0.0, 1.0)
			var allowed: int = maxi((wave_max_enemies - reserved_elites) - count_alive, 0)
			if allowed > 0:
				var min_batch: int = 1 if ramp < 0.3 else 2
				var max_batch: int = 2 if ramp < 0.55 else 3
				if wave_index >= 4:
					max_batch = 4
				var batch: int = mini(_spawn_rng.randi_range(min_batch, max_batch), allowed)
				for i in range(batch):
					_queue_spawn(_pick_enemy_data_by_port(), false)
				if wave_index == 4 or wave_index == 5:
					SignalBus.formation_queued.emit(wave_index, &"regular", wave_elapsed)
			var base_interval: float = lerpf(EARLY_SPAWN_INTERVAL, 0.85, ramp)
			_timer = maxf(base_interval / maxf(rate_mult, 0.7), 0.55)


func _trigger_late_event(ev: Dictionary) -> void:
	var count_alive: int = get_tree().get_nodes_in_group(&"enemies").size() + _pending_spawns.size()
	var reserved_elites: int = _elite_spawn_times.size() + _deferred_elites.size()
	var budget: int = maxi((wave_max_enemies - reserved_elites) - count_alive, 0)
	if budget <= 0:
		wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
		return
	var half: Vector2 = GameState.ARENA_HALF_SIZE - Vector2(48.0, 48.0)
	var kind: StringName = ev.get("kind", &"pincer_2")

	var active_colors: int = 0
	if active_port != null:
		if active_port.red_ratio > 0.01: active_colors += 1
		if active_port.blue_ratio > 0.01: active_colors += 1
		if active_port.purple_ratio > 0.01: active_colors += 1
	var is_mono_port: bool = (active_port != null and active_colors <= 1)

	match kind:
		&"pincer_2":
			var per_dir: int = int(ev.get("per_dir", 4))
			var axis: float = _spawn_rng.randf() * PI
			var dirs: Array[float] = [axis, axis + PI]
			for ang in dirs:
				for k in range(per_dir):
					if budget <= 0:
						wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
						return
					var pos: Vector2 = _pick_directional_spawn(ang, 0.35, 340.0, 470.0, half)
					if pos != Vector2.INF:
						_queue_spawn_at(pos, _pick_enemy_data_by_port(), false, &"event")
						budget -= 1
					else:
						wave_spawn_stats["skipped_no_pos"] = int(wave_spawn_stats.get("skipped_no_pos", 0)) + 1

		&"focus_push":
			var cnt: int = int(ev.get("count", 7))
			var focus_ang: float = _spawn_rng.randf() * TAU
			var squad_data: EnemyData = _pick_enemy_data_by_port()
			for k in range(cnt):
				if budget <= 0:
					wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
					return
				var pos: Vector2 = _pick_directional_spawn(focus_ang, 0.42, 330.0, 460.0, half)
				if pos != Vector2.INF:
					_queue_spawn_at(pos, squad_data, false, &"event")
					budget -= 1
				else:
					wave_spawn_stats["skipped_no_pos"] = int(wave_spawn_stats.get("skipped_no_pos", 0)) + 1

		&"pincer_3":
			var per_d: int = int(ev.get("per_dir", 3))
			var base_a: float = _spawn_rng.randf() * TAU
			# 3 个方向各间隔 90°，刻意留出 90° 可读撤离缺口，并在有效期内避让常规刷新
			var dirs3: Array[float] = [base_a, base_a + PI * 0.5, base_a + PI]
			_active_corridor_angle = base_a + PI * 1.5
			_active_corridor_half_width = PI * 0.25
			_active_corridor_until = wave_elapsed + 3.2
			for ang in dirs3:
				for k in range(per_d):
					if budget <= 0:
						wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
						return
					var pos: Vector2 = _pick_directional_spawn(ang, 0.28, 340.0, 480.0, half)
					if pos != Vector2.INF:
						_queue_spawn_at(pos, _pick_enemy_data_by_port(), false, &"event")
						budget -= 1
					else:
						wave_spawn_stats["skipped_no_pos"] = int(wave_spawn_stats.get("skipped_no_pos", 0)) + 1

		&"combo_line":
			var per_s: int = int(ev.get("per_side", 4))
			var front_a: float = _spawn_rng.randf() * TAU
			var back_a: float = front_a + PI * 0.72
			var has_blue: bool = active_port == null or active_port.blue_ratio > 0.01
			var has_red: bool = active_port == null or active_port.red_ratio > 0.01
			var has_purple: bool = active_port == null or active_port.purple_ratio > 0.01
			for k in range(per_s):
				if budget <= 0:
					wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
					return
				var front_data: EnemyData = _pick_enemy_data_by_port()
				if not is_mono_port and (has_red or has_purple):
					var m_tot: float = (active_port.red_ratio if active_port != null else 0.5) + (active_port.purple_ratio if active_port != null else 0.5)
					if _spawn_rng.randf() * maxf(m_tot, 0.001) < (active_port.red_ratio if active_port != null else 0.5):
						front_data = ENEMY_BRUTE_DATA
					else:
						front_data = ENEMY_WORM_DATA
				var pf: Vector2 = _pick_directional_spawn(front_a, 0.34, 320.0, 420.0, half)
				if pf != Vector2.INF:
					_queue_spawn_at(pf, front_data, false, &"event")
					budget -= 1
				else:
					wave_spawn_stats["skipped_no_pos"] = int(wave_spawn_stats.get("skipped_no_pos", 0)) + 1
			for k in range(per_s):
				if budget <= 0:
					wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
					return
				var back_data: EnemyData = _pick_enemy_data_by_port() if is_mono_port else (ENEMY_TRACER_DATA if has_blue else _pick_enemy_data_by_port())
				var pb: Vector2 = _pick_directional_spawn(back_a, 0.36, 360.0, 500.0, half)
				if pb != Vector2.INF:
					_queue_spawn_at(pb, back_data, false, &"event")
					budget -= 1
				else:
					wave_spawn_stats["skipped_no_pos"] = int(wave_spawn_stats.get("skipped_no_pos", 0)) + 1


func _pick_directional_spawn(base_angle: float, spread: float, min_d: float, max_d: float, half: Vector2) -> Vector2:
	var center: Vector2 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector2.ZERO
	for attempt in range(8):
		var a: float = base_angle + _spawn_rng.randf_range(-spread, spread)
		var d: float = _spawn_rng.randf_range(min_d, max_d)
		var cand: Vector2 = center + Vector2.from_angle(a) * d
		cand.x = clampf(cand.x, -half.x, half.x)
		cand.y = clampf(cand.y, -half.y, half.y)
		if cand.distance_to(center) >= MIN_SPAWN_DIST:
			return cand
	return Vector2.INF


func _pick_enemy_data_by_port() -> EnemyData:
	var r: float = 0.34
	var b: float = 0.33
	var p: float = 0.33
	if active_port != null and wave_index >= 2:
		r = active_port.red_ratio
		b = active_port.blue_ratio
		p = active_port.purple_ratio
	var total: float = maxf(r + b + p, 0.001)
	var roll: float = _spawn_rng.randf() * total
	if roll < r:
		return ENEMY_BRUTE_DATA
	elif roll < r + b:
		return ENEMY_TRACER_DATA
	else:
		return ENEMY_WORM_DATA


func _queue_spawn(data: EnemyData, is_elite: bool) -> void:
	_queue_spawn_at(_pick_spawn_position(), data, is_elite, &"elite" if is_elite else &"regular")


func _queue_spawn_with_source(data: EnemyData, is_elite: bool, src: StringName) -> void:
	_queue_spawn_at(_pick_spawn_position(), data, is_elite, src)


func _queue_spawn_at(pos: Vector2, data: EnemyData, is_elite: bool, src: StringName = &"regular") -> void:
	_pending_spawns.append({
		"pos": pos,
		"data": data,
		"elite": is_elite,
		"source": src,
		"time": SPAWN_TELEGRAPH_TIME,
	})
	var key: String = "queued_elites" if src == &"elite" else ("queued_" + String(src))
	if wave_spawn_stats.has(key):
		wave_spawn_stats[key] = int(wave_spawn_stats[key]) + 1


func _pick_spawn_position_avoiding_corridor() -> Vector2:
	if wave_elapsed >= _active_corridor_until:
		return _pick_spawn_position()
	var half: Vector2 = GameState.ARENA_HALF_SIZE - Vector2(48.0, 48.0)
	var center: Vector2 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector2.ZERO
	for attempt in range(16):
		var angle: float = _spawn_rng.randf() * TAU
		if absf(angle_difference(angle, _active_corridor_angle)) < _active_corridor_half_width:
			continue
		var dist: float = _spawn_rng.randf_range(340.0, 580.0)
		var candidate: Vector2 = center + Vector2.from_angle(angle) * dist
		candidate.x = clampf(candidate.x, -half.x, half.x)
		candidate.y = clampf(candidate.y, -half.y, half.y)
		if candidate.distance_to(center) >= MIN_SPAWN_DIST:
			return candidate
	return _pick_spawn_position()


func _pick_spawn_position() -> Vector2:
	return _pick_spawn_position_in_bounds(GameState.ARENA_HALF_SIZE - Vector2(48.0, 48.0))


func _pick_spawn_position_in_bounds(half: Vector2) -> Vector2:
	var center: Vector2 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector2.ZERO

	for attempt in range(16):
		var angle: float = _spawn_rng.randf() * TAU
		var dist: float = _spawn_rng.randf_range(340.0, 580.0)
		var candidate: Vector2 = center + Vector2.from_angle(angle) * dist
		candidate.x = clampf(candidate.x, -half.x, half.x)
		candidate.y = clampf(candidate.y, -half.y, half.y)
		if candidate.distance_to(center) >= MIN_SPAWN_DIST:
			return candidate

	var corners: Array[Vector2] = [
		Vector2(-half.x, -half.y),
		Vector2(half.x, -half.y),
		Vector2(half.x, half.y),
		Vector2(-half.x, half.y),
	]
	var farthest: Vector2 = corners[0]
	var best_dist_sq: float = -1.0
	for corner in corners:
		var d_sq: float = corner.distance_squared_to(center)
		if d_sq > best_dist_sq:
			best_dist_sq = d_sq
			farthest = corner
	return farthest


func _spawn_enemy_immediate(pos: Vector2, data: EnemyData, is_elite: bool, src: StringName = &"regular") -> void:
	if _enemies_container == null or not is_instance_valid(_enemies_container):
		return
	if get_tree().get_nodes_in_group(&"enemies").size() >= wave_max_enemies:
		if is_elite:
			_deferred_elites.append(data)
		else:
			wave_spawn_stats["skipped_cap"] = int(wave_spawn_stats.get("skipped_cap", 0)) + 1
		return
	var enemy: Node2D = BASE_ENEMY_SCENE.instantiate() as Node2D
	# 必须先设置位置再 add_child()，避免物理引擎首帧在 (0, 0) 原点与主角发生重叠误伤
	if _enemies_container is Node2D:
		enemy.position = (_enemies_container as Node2D).to_local(pos)
	else:
		enemy.position = pos
	_enemies_container.add_child(enemy)
	enemy.call(&"setup", data, is_elite)
	total_spawned_this_wave += 1
	var skey: String = "spawned_elites" if src == &"elite" else ("spawned_" + String(src))
	if wave_spawn_stats.has(skey):
		wave_spawn_stats[skey] = int(wave_spawn_stats[skey]) + 1


func _draw() -> void:
	for entry in _pending_spawns:
		var pos: Vector2 = to_local(entry["pos"])
		var data: EnemyData = entry["data"] as EnemyData
		var is_elite: bool = bool(entry.get("elite", false))
		var frac: float = 1.0 - clampf(float(entry["time"]) / SPAWN_TELEGRAPH_TIME, 0.0, 1.0)
		var base_c: Color = Scope.AMBER if is_elite else Scope.channel(data.color_type)
		var col: Color = Color(base_c, lerpf(0.25, 0.95, frac))
		var r: float = lerpf(36.0 if is_elite else 32.0, data.body_radius * (1.5 if is_elite else 1.0), frac)
		draw_rect(Rect2(pos - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), col, false, 3.0 if is_elite else 2.0)
		draw_line(pos + Vector2(-8.0, 0.0), pos + Vector2(8.0, 0.0), col, 1.5)
		draw_line(pos + Vector2(0.0, -8.0), pos + Vector2(0.0, 8.0), col, 1.5)
