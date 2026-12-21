extends SceneTree

# M3.2.1 P2-07: Complete 6 Tier-2 Forms + 1 Tier-1-entering-W4 Economy Table (A vs C)
# Covers seeds 17, 31, 59 + per-color drops/pickups, expired & wave-end skipped fragments,
# detonation consumed fragments, singularity overclock, actual P03 heal (in dedicated P03 control rows), end shield.

const SEEDS: Array[int] = [17, 31, 59]

var _gs: Node = null
var _bus: Node = null
var _out_dir: String = ""
var _drop_c: Array[int] = [0, 0, 0, 0]
var _pick_c: Array[int] = [0, 0, 0, 0]
var _det_starts: int = 0
var _det_consumed: int = 0
var _det_kills: int = 0
var _singular: int = 0
var _p03_heal: float = 0.0
var _last_hp_for_heal: float = 0.0
var _last_frag_pop_t: float = -1.0
var _skip_expired: int = 0
var _tracked_frags: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _move(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		for act in ["move_up", "move_down", "move_right", "move_left"]:
			Input.action_release(act)
		return
	var h: Vector2 = v.normalized()
	for pair in [["move_up", -h.y], ["move_down", h.y], ["move_right", h.x], ["move_left", -h.x]]:
		if float(pair[1]) > 0.382:
			Input.action_press(String(pair[0]))
		else:
			Input.action_release(String(pair[0]))


func _make_balanced_port(w: int) -> Resource:
	var port: Resource = _gs.call(&"make_balanced_port", "econ_w%d" % w, "安全")
	port.set("spawn_rate_mult", 1.0)
	port.set("affix_id", &"none")
	port.set("extra_elites", 0)
	return port


func _run_batch(mode: String, fd: Dictionary, key: int, with_p03: bool, lines: Array[String]) -> void:
	seed(key)
	_gs.call(&"reset_run")
	_gs.set("enable_late_wave_bursts", mode == "C")
	var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(g)
	current_scene = g
	var p: Node2D = g.get_node("Player") as Node2D
	var sp: Node2D = g.get_node("TestSpawner") as Node2D
	var ui: CanvasLayer = g.get_node("IntermissionUI") as CanvasLayer
	sp.call(&"stop_wave")
	var fres: Resource = load(String(fd["path"]))
	_gs.set("current_tier", int(fd["tier"]))
	if int(fd["tier"]) == 1:
		_gs.set("primary_color", 1)
	_gs.set("current_form", fres)
	p.call(&"apply_form", fres, false)
	if with_p03:
		for pt in _gs.get("_patch_catalog"):
			if pt.patch_id == &"P03":
				_gs.call(&"install_patch", pt)
				break
	p.set("hp", float(p.get("max_hp")) * (0.75 if with_p03 else 1.0))
	p.set("_invuln_timer", 0.0)
	p.set("overload_shield", 0.0)
	p.global_position = Vector2(505.0, 0.0)
	await _wait_frames(3)

	for w in [4, 5]:
		seed(key * 100 + w)
		sp.call(&"set_spawn_seed", key * 100 + w)
		var port: Resource = _make_balanced_port(w)
		if w == 4:
			sp.call(&"start_wave", 4, port)
		else:
			ui.get_node("Overlay").visible = false
			_bus.intermission_completed.emit(port)
		await process_frame

		_drop_c = [0, 0, 0, 0]
		_pick_c = [0, 0, 0, 0]
		_det_starts = 0
		_det_consumed = 0
		_det_kills = 0
		_singular = 0
		_p03_heal = 0.0
		_skip_expired = 0
		_tracked_frags.clear()
		_last_hp_for_heal = float(p.get("hp"))
		_last_frag_pop_t = -1.0

		var samples: int = 0
		var zeros: int = 0
		var peak: int = 0
		var sum_a: float = 0.0
		var next_s: float = 0.0
		var frames: int = 0
		while frames < 9000 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")):
			Input.action_release("detonate")
			var et: float = float(sp.get("wave_elapsed"))
			# Track spawned fragments & detect expired ones cleanly
			for fn in get_nodes_in_group(&"fragments"):
				if not is_instance_valid(fn):
					continue
				var fid: int = fn.get_instance_id()
				if not _tracked_frags.has(fid):
					var c_i: int = int(fn.get("color_type"))
					var v_i: int = int(fn.get("value"))
					_tracked_frags[fid] = {"c": c_i, "v": v_i, "life": float(fn.get("_life_timer"))}
					if c_i >= 0 and c_i < 4:
						_drop_c[c_i] += v_i
				else:
					_tracked_frags[fid]["life"] = float(fn.get("_life_timer"))
			var to_rm: Array[int] = []
			for fid in _tracked_frags.keys():
				if not is_instance_id_valid(int(fid)):
					if float(_tracked_frags[fid]["life"]) <= 0.2:
						_skip_expired += int(_tracked_frags[fid]["v"])
					to_rm.append(int(fid))
			for fid_r in to_rm:
				_tracked_frags.erase(fid_r)

			var cur_hp: float = float(p.get("hp"))
			if with_p03 and cur_hp > _last_hp_for_heal + 0.1 and _last_frag_pop_t >= 0.0 and (float(_gs.get("elapsed_time")) - _last_frag_pop_t) < 0.05:
				_p03_heal += (cur_hp - _last_hp_for_heal)
			_last_hp_for_heal = cur_hp

			if et >= next_s:
				next_s += 0.1
				var t_orb: float = et + (55.0 if w == 5 else 0.0)
				_move(Vector2(505.0 * cos(t_orb * 0.39), 330.0 * sin(t_orb * 0.39)) - p.global_position)
				var alive_n: int = 0
				var near_n: int = 0
				var can_hit: bool = false
				var f_raw: Variant = p.get("_targeted_fragment")
				var f_tgt: Node2D = (f_raw as Node2D) if is_instance_valid(f_raw) else null
				for en in get_nodes_in_group(&"enemies"):
					if is_instance_valid(en) and not bool(en.get("is_dead")):
						alive_n += 1
						if p.global_position.distance_to((en as Node2D).global_position) < 200.0:
							near_n += 1
						if f_tgt != null and is_instance_valid(f_tgt) and f_tgt.global_position.distance_to((en as Node2D).global_position) < 114.0:
							can_hit = true
				if float(p.get("_detonate_cd_timer")) <= 0.0 and can_hit and near_n >= 1:
					Input.action_press("detonate")
				samples += 1
				sum_a += float(alive_n)
				if alive_n == 0: zeros += 1
				if alive_n > peak: peak = alive_n
			frames += 1
			await process_frame

		var skip_wave_end: int = 0
		for fn_end in get_nodes_in_group(&"fragments"):
			if is_instance_valid(fn_end) and not bool(fn_end.get("is_being_absorbed")) and not bool(fn_end.get("is_detonating")):
				skip_wave_end += int(fn_end.get("value"))

		_move(Vector2.ZERO)
		Input.action_release("detonate")
		var label_form: String = String(fd["id"]) + ("_P03" if with_p03 else "")
		var row: String = "%s,%s,%d,%d,%d,%.2f,%d,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.1f,%s,%.1f,%.1f,%.1f,%s" % [
			mode, label_form, key, w, int(sp.get("total_spawned_this_wave")),
			100.0 * float(zeros) / float(maxi(samples, 1)), peak,
			sum_a / float(maxi(samples, 1)),
			_drop_c[1], _drop_c[2], _drop_c[3],
			_pick_c[1], _pick_c[2], _pick_c[3],
			_skip_expired, skip_wave_end,
			_det_starts, _det_consumed, _det_kills, _singular, _p03_heal,
			String(_gs.get("current_form").form_id), float(p.get("hp")), float(p.get("max_hp")),
			float(p.get("overload_shield")),
			"DEAD" if bool(_gs.get("is_game_over")) else "CLEAR"
		]
		lines.append(row)
		print("ECON_ROW ", row)
		if bool(_gs.get("is_game_over")):
			break

	g.queue_free()
	await _wait_frames(4)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_2_1_economy")
	DirAccess.make_dir_recursive_absolute(_out_dir)

	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	_bus.fragment_absorbed.connect(func(c: int, v: int) -> void:
		if c >= 0 and c < 4:
			_pick_c[c] += v
	)
	_bus.fragment_chain_exploded.connect(func(i: int, _p: Vector2) -> void:
		_det_consumed += 1
		if i == 1:
			_det_starts += 1
		if i >= 4:
			_last_frag_pop_t = float(_gs.get("elapsed_time"))
	)
	_bus.enemy_killed.connect(func(_e: Node2D, _c: int, s: StringName) -> void:
		if s == &"explosion": _det_kills += 1
	)
	_bus.singularity_overload_triggered.connect(func(_d: float) -> void: _singular += 1)

	var header: String = "mode,form_start,seed,wave,spawned,zero_pct,peak_alive,avg_alive,drop_r,drop_b,drop_p,pick_r,pick_b,pick_p,skip_expired,skip_wave_end,det_starts,det_consumed,det_kills,singular,p03_heal,end_form,end_hp,max_hp,end_shield,result"
	var lines: Array[String] = []
	var forms: Array[Dictionary] = [
		{"id": "red_t2", "tier": 2, "path": "res://resources/forms/form_red_t2.tres"},
		{"id": "blue_t2", "tier": 2, "path": "res://resources/forms/form_blue_t2.tres"},
		{"id": "purple_t2", "tier": 2, "path": "res://resources/forms/form_purple_t2.tres"},
		{"id": "red_blue_t2", "tier": 2, "path": "res://resources/forms/form_red_blue_t2.tres"},
		{"id": "red_purple_t2", "tier": 2, "path": "res://resources/forms/form_red_purple_t2.tres"},
		{"id": "blue_purple_t2", "tier": 2, "path": "res://resources/forms/form_blue_purple_t2.tres"},
		{"id": "red_t1_start", "tier": 1, "path": "res://resources/forms/form_red_t1.tres"},
	]

	for mode in ["A", "C"]:
		for fd in forms:
			for key in SEEDS:
				await _run_batch(mode, fd, key, false, lines)
		# Dedicated P03 control batch for actual P03 heal measurement
		await _run_batch(mode, forms[4], 17, true, lines)

	var fp: String = _out_dir.path_join("six_forms_economy_AC.csv")
	var fw: FileAccess = FileAccess.open(fp, FileAccess.WRITE)
	if fw != null:
		fw.store_line(header)
		for ln in lines: fw.store_line(ln)
		fw.close()
	print("WROTE_ECONOMY_CSV ", fp, " rows=", lines.size())
	Engine.time_scale = 1.0
	paused = false
	quit(0)
