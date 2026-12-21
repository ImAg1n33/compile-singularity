extends SceneTree

# M3.2 Wave 4 & 5 Real-Scene A/B/C Pace Comparison Harness
# Uses real Main.tscn scene loop, real Input actions, real fragment pickup & async chain detonation.
# Never uses synchronous _trigger_sync_detonate_chain shortcuts.
# Usage:
#   godot --headless --fixed-fps 60 --script res://tests/verify_m32_wave45_abc.gd -- --mode=A|B|C --group=1|2|3|all --out=<dir>

const MAIN_SEEDS: Array[int] = [17, 31, 59]
const HOLDOUT_SEEDS: Array[int] = [73, 101, 137]

var _mode: String = "A"
var _group: String = "1"
var _out_dir: String = ""

var _gs: Node = null
var _bus: Node = null

var _det_starts: int = 0
var _det_kills: int = 0
var _det_dmg: float = 0.0
var _det_eff_count: int = 0
var _current_chain_active: bool = false
var _current_chain_hit: bool = false
var _current_chain_start_t: float = 0.0
var _max_chain_dur: float = 0.0
var _chain_hits_map: Dictionary = {}
var _chain_start_times: Dictionary = {}
var _active_chain_id: int = 0
var _script_failures: Array[String] = []
var _simulate_fail: String = ""
var _samples: Array[String] = []
var _write_samples: bool = true


func _init() -> void:
	call_deferred("_run")


func _parse_args() -> bool:
	var mode_set: bool = false
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--mode="):
			_mode = a.substr(7).to_upper()
			mode_set = true
		elif a.begins_with("--group="):
			_group = a.substr(8).to_lower()
		elif a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--simulate-fail="):
			_simulate_fail = a.substr(16).to_lower()
		elif a == "--no-samples":
			_write_samples = false
	if not mode_set:
		_mode = "A"
	if _mode == "B":
		printerr("ERROR: mode=B is the frozen M3.1 historical baseline (not live in M3.2/M3.2.1); refusing to run C as B.")
		return false
	if _mode != "A" and _mode != "C":
		printerr("ERROR: Invalid --mode='%s'. Allowed values: A, C." % _mode)
		return false
	if not (_group in ["1", "2", "3", "all"]):
		printerr("ERROR: Invalid --group='%s'. Allowed values: 1, 2, 3, all." % _group)
		return false
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_2_1_waves")
	var mk_err: int = DirAccess.make_dir_recursive_absolute(_out_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(_out_dir):
		printerr("ERROR: Cannot create output dir '%s' (err=%d)" % [_out_dir, mk_err])
		return false
	return true


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _move(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		for act in ["move_up", "move_down", "move_right", "move_left"]:
			Input.action_release(act)
		return
	var h: Vector2 = v.normalized()
	var pairs: Array = [["move_up", -h.y], ["move_down", h.y], ["move_right", h.x], ["move_left", -h.x]]
	for pair in pairs:
		if float(pair[1]) > 0.382:
			Input.action_press(String(pair[0]))
		else:
			Input.action_release(String(pair[0]))


func _release_all_inputs() -> void:
	_move(Vector2.ZERO)
	Input.action_release("detonate")


func _connect_signals() -> void:
	_bus.enemy_killed.connect(func(_e: Node2D, _c: int, s: StringName) -> void:
		if s == &"explosion":
			_det_kills += 1
	)
	_bus.damage_dealt.connect(func(_e: Node2D, d: float, s: StringName) -> void:
		if s == &"explosion":
			_det_dmg += d
			_current_chain_hit = true
			var cid: int = int(_gs.get("active_explosion_chain_id"))
			if cid > 0:
				_chain_hits_map[cid] = true
			elif _active_chain_id > 0:
				_chain_hits_map[_active_chain_id] = true
	)
	_bus.fragment_chain_exploded.connect(func(idx: int, _pos: Vector2) -> void:
		var cid: int = int(_gs.get("active_explosion_chain_id"))
		var now_t: float = float(_gs.get("elapsed_time"))
		if idx == 1:
			_det_starts += 1
			if cid > 0:
				_active_chain_id = cid
				_chain_start_times[cid] = now_t
			else:
				_active_chain_id = _det_starts
				_chain_start_times[_active_chain_id] = now_t
			_current_chain_start_t = now_t
			_current_chain_active = true
		var start_t: float = float(_chain_start_times.get(cid if cid > 0 else _active_chain_id, _current_chain_start_t))
		var dur: float = now_t - start_t
		if dur > _max_chain_dur:
			_max_chain_dur = dur
		if _current_chain_hit and cid > 0:
			_chain_hits_map[cid] = true
		_current_chain_hit = false
	)


func _reset_det_metrics() -> void:
	_det_starts = 0
	_det_kills = 0
	_det_dmg = 0.0
	_det_eff_count = 0
	_current_chain_active = false
	_current_chain_hit = false
	_current_chain_start_t = 0.0
	_max_chain_dur = 0.0
	_chain_hits_map.clear()
	_chain_start_times.clear()
	_active_chain_id = 0


func _make_balanced_port(wave_idx: int) -> Resource:
	var port: Resource = _gs.call(&"make_balanced_port", "paired_w%d" % wave_idx, "安全")
	port.set("spawn_rate_mult", 1.0)
	port.set("affix_id", &"none")
	port.set("extra_elites", 0)
	return port


func _append_csv_line(filename: String, header: String, line: String) -> void:
	var full_path: String = _out_dir.path_join(filename)
	var exists: bool = FileAccess.file_exists(full_path)
	var f: FileAccess = FileAccess.open(full_path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if f == null:
		push_error("Failed to open CSV: " + full_path)
		return
	if exists:
		f.seek_end()
	else:
		f.store_line(header)
	f.store_line(line)
	f.close()


func _record_failure(msg: String) -> void:
	_script_failures.append(msg)
	printerr("[SCRIPT_FAIL] ", msg)


func _write_csv_fresh(filename: String, header: String, lines: Array[String]) -> bool:
	var full_path: String = _out_dir.path_join(filename)
	var f: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		_record_failure("Failed to open CSV for write: %s (err=%d)" % [full_path, FileAccess.get_open_error()])
		return false
	f.store_line(header)
	for ln in lines:
		f.store_line(ln)
	var w_err: int = f.get_error()
	f.close()
	if w_err != OK:
		_record_failure("CSV write error: %s (err=%d)" % [full_path, w_err])
		return false
	return true


func _run_group_trials(seeds: Array[int], group_label: String, csv_name: String) -> void:
	var bursts_on: bool = (_mode == "C")
	var header: String = "mode,group,seed,strategy,wave,spawned,samples,zero_samples,zero_pct,peak_alive,avg_alive,w4_40_44_avg,w4_44_51_avg,w5_36_43_avg,w5_43_56_avg,seg_detail,first_hurt_s,end_hp,det_starts,eff_det,det_kills,det_dmg,max_chain_dur_s,near200_avg,near200_peak,result"
	var lines: Array[String] = []
	var strategies: Array[String] = ["extreme_blue_no_detonate", "hammer_no_detonate", "hammer_active_detonate"]
	var expected_rows: int = seeds.size() * strategies.size() * 2

	for strat in strategies:
		for key in seeds:
			seed(key)
			_gs.call(&"reset_run")
			_gs.set("enable_late_wave_bursts", bursts_on)
			var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
			root.add_child(g)
			current_scene = g
			var p: Node2D = g.get_node("Player") as Node2D
			var sp: Node2D = g.get_node("TestSpawner") as Node2D
			var ui: CanvasLayer = g.get_node("IntermissionUI") as CanvasLayer
			sp.call(&"stop_wave")
			_gs.set("current_tier", 2)
			var form_path: String = "res://resources/forms/form_blue_t2.tres" if strat == "extreme_blue_no_detonate" else "res://resources/forms/form_red_purple_t2.tres"
			var form_res: Resource = load(form_path)
			_gs.set("current_form", form_res)
			p.call(&"apply_form", form_res, false)
			p.set("hp", float(p.get("max_hp")))
			p.set("_invuln_timer", 0.0)
			p.set("_detonate_cd_timer", 0.0)
			p.set("overload_shield", 0.0)
			p.global_position = Vector2(505.0, 0.0)
			await _wait_frames(4)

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

				var sample: int = 0
				var zero: int = 0
				var peak: int = 0
				var total_alive_sum: float = 0.0
				var near_sum: float = 0.0
				var near_peak: int = 0
				var w4_40_44_s: float = 0.0
				var w4_40_44_n: int = 0
				var w4_44_51_s: float = 0.0
				var w4_44_51_n: int = 0
				var w5_36_43_s: float = 0.0
				var w5_36_43_n: int = 0
				var w5_43_56_s: float = 0.0
				var w5_43_56_n: int = 0
				var seg_sums: PackedFloat64Array = PackedFloat64Array([0, 0, 0, 0, 0, 0, 0])
				var seg_cnts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0])

				var first_hurt: float = -1.0
				var prev_hp: float = float(p.get("hp"))
				var frames: int = 0
				var next_sample: float = 0.0
				_reset_det_metrics()

				while frames < 9500 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")):
					Input.action_release("detonate")
					var et: float = float(sp.get("wave_elapsed"))
					if float(p.get("hp")) < prev_hp - 0.01 and first_hurt < 0.0:
						first_hurt = et
					if et >= next_sample:
						next_sample += 0.1
						var t_orb: float = et + (55.0 if w == 5 else 0.0)
						var target_pos: Vector2 = Vector2(505.0 * cos(t_orb * 0.39), 330.0 * sin(t_orb * 0.39))
						_move(target_pos - p.global_position)

						var alive_n: int = 0
						var near_n: int = 0
						var can_hit: bool = false
						var f_raw: Variant = p.get("_targeted_fragment")
						var f_tgt: Node2D = (f_raw as Node2D) if is_instance_valid(f_raw) else null
						for en in get_nodes_in_group(&"enemies"):
							if not is_instance_valid(en) or bool(en.get("is_dead")):
								continue
							alive_n += 1
							var ep: Vector2 = (en as Node2D).global_position
							if p.global_position.distance_to(ep) < 200.0:
								near_n += 1
							if f_tgt != null and is_instance_valid(f_tgt) and f_tgt.global_position.distance_to(ep) < 114.0:
								can_hit = true

						if strat == "hammer_active_detonate" and float(p.get("_detonate_cd_timer")) <= 0.0 and can_hit and near_n >= 1:
							Input.action_press("detonate")

						if _write_samples:
							_samples.append("%s,%s,%s,%d,%d,%.5f,%d,%d,%.3f,%.3f" % [_mode, group_label, strat, key, w, et, alive_n, near_n, float(p.get("hp")), float(p.get("overload_shield"))])
						sample += 1
						total_alive_sum += float(alive_n)
						near_sum += float(near_n)
						if alive_n == 0:
							zero += 1
						if alive_n > peak:
							peak = alive_n
						if near_n > near_peak:
							near_peak = near_n

						var seg_i: int = _segment_index(w, et)
						seg_sums[seg_i] += float(alive_n)
						seg_cnts[seg_i] += 1
						if w == 4:
							if et >= 40.0 and et < 44.0:
								w4_40_44_s += float(alive_n)
								w4_40_44_n += 1
							elif et >= 44.0 and et < 51.0:
								w4_44_51_s += float(alive_n)
								w4_44_51_n += 1
						else:
							if et >= 36.0 and et < 43.0:
								w5_36_43_s += float(alive_n)
								w5_36_43_n += 1
							elif et >= 43.0 and et < 56.0:
								w5_43_56_s += float(alive_n)
								w5_43_56_n += 1

					frames += 1
					await process_frame

				_release_all_inputs()
				# Wait briefly for any in-flight chain to finish so final metrics settle cleanly
				if _det_starts > 0 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")):
					await _wait_frames(30)

				var spawned: int = int(sp.get("total_spawned_this_wave"))
				var zero_pct: float = 100.0 * float(zero) / float(maxi(sample, 1))
				var avg_alive: float = total_alive_sum / float(maxi(sample, 1))
				var near_avg: float = near_sum / float(maxi(sample, 1))
				var seg_strs: PackedStringArray = PackedStringArray()
				for si in range(7):
					var sv: float = seg_sums[si] / float(maxi(seg_cnts[si], 1))
					seg_strs.append("%.2f" % sv)
				var timed_out: bool = (frames >= 9500 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")))
				if _simulate_fail == "timeout":
					timed_out = true
				if timed_out:
					_record_failure("Timeout in %s mode=%s seed=%d strat=%s w=%d frames=%d" % [group_label, _mode, key, strat, w, frames])
				if sample <= 0:
					_record_failure("Missing samples in %s mode=%s seed=%d strat=%s w=%d" % [group_label, _mode, key, strat, w])
				var res_str: String = "TIMEOUT" if timed_out else ("DEAD" if bool(_gs.get("is_game_over")) else "CLEAR")
				var eff_cnt: int = _chain_hits_map.size()
				var row: String = "%s,%s,%d,%s,%d,%d,%d,%d,%.2f,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%s,%.2f,%.2f,%d,%d,%d,%.1f,%.3f,%.2f,%d,%s" % [
					_mode, group_label, key, strat, w, spawned, sample, zero, zero_pct, peak, avg_alive,
					w4_40_44_s / float(maxi(w4_40_44_n, 1)),
					w4_44_51_s / float(maxi(w4_44_51_n, 1)),
					w5_36_43_s / float(maxi(w5_36_43_n, 1)),
					w5_43_56_s / float(maxi(w5_43_56_n, 1)),
					"|".join(seg_strs),
					first_hurt, float(p.get("hp")), _det_starts, eff_cnt, _det_kills, _det_dmg, _max_chain_dur, near_avg, near_peak, res_str
				]
				lines.append(row)
				print("WAVE_ROW ", row)
				if bool(_gs.get("is_game_over")):
					break

			g.queue_free()
			await _wait_frames(5)

	if lines.size() != expected_rows:
		_record_failure("Row count mismatch in %s: got=%d expected=%d" % [csv_name, lines.size(), expected_rows])
	if _write_csv_fresh(csv_name, header, lines):
		print("WROTE_CSV ", _out_dir.path_join(csv_name), " rows=", lines.size())


func _segment_index(w: int, et: float) -> int:
	if w == 4:
		if et < 12.0: return 0
		if et < 18.0: return 1
		if et < 32.0: return 2
		if et < 40.0: return 3
		if et < 44.0: return 4
		if et < 51.0: return 5
		return 6
	else:
		if et < 12.0: return 0
		if et < 20.0: return 1
		if et < 28.0: return 2
		if et < 36.0: return 3
		if et < 43.0: return 4
		if et < 56.0: return 5
		return 6


func _run_group2_causal() -> void:
	var bursts_on: bool = (_mode == "C")
	var header: String = "mode,seed,branch,t0_s,pre_pos,pre_hp,pre_alive,pre_frags,near200_3s_peak,near200_3s_avg,hp_lost_3s,end_hp,det_starts,eff_det,det_kills,det_dmg,max_chain_dur_s,result"
	var lines: Array[String] = []

	for key in MAIN_SEEDS:
		var pre_snapshots: Array[String] = []
		var trigger_t0: float = -1.0
		var branch_results: Dictionary = {}

		for branch in ["detonate_now", "hold_3s"]:
			seed(key)
			_gs.call(&"reset_run")
			_gs.set("enable_late_wave_bursts", bursts_on)
			var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
			root.add_child(g)
			current_scene = g
			# Disconnect wall-clock hitstop on Main during causal parity test so both branches share identical fixed-fps state before t0
			if _bus.hitstop_requested.is_connected(Callable(g, &"_on_hitstop_requested")):
				_bus.hitstop_requested.disconnect(Callable(g, &"_on_hitstop_requested"))
			Engine.time_scale = 1.0
			var p: Node2D = g.get_node("Player") as Node2D
			var sp: Node2D = g.get_node("TestSpawner") as Node2D
			sp.call(&"stop_wave")
			_gs.set("current_tier", 2)
			var form_res: Resource = load("res://resources/forms/form_red_purple_t2.tres")
			_gs.set("current_form", form_res)
			p.call(&"apply_form", form_res, false)
			p.set("hp", float(p.get("max_hp")))
			p.set("_invuln_timer", 0.0)
			p.set("_detonate_cd_timer", 0.0)
			p.set("overload_shield", 0.0)
			p.global_position = Vector2(505.0, 0.0)
			await _wait_frames(4)

			seed(key * 100 + 5)
			sp.call(&"set_spawn_seed", key * 100 + 5)
			sp.call(&"start_wave", 5, _make_balanced_port(5))
			await process_frame

			_reset_det_metrics()
			var t0_hit: float = -1.0
			var pre_pos: String = ""
			var pre_hp: float = -1.0
			var pre_alive: int = -1
			var pre_frags: int = -1
			var hp_at_t0: float = -1.0
			var hp_after_3s: float = -1.0
			var near3_peak: int = 0
			var near3_sum: float = 0.0
			var near3_n: int = 0
			var fired_once: bool = false
			var next_sample: float = 0.0
			var frames: int = 0

			while frames < 9500 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")):
				Input.action_release("detonate")
				var et: float = float(sp.get("wave_elapsed"))
				if et >= next_sample:
					next_sample += 0.1
					var t_orb: float = et + 55.0
					var target_pos: Vector2 = Vector2(505.0 * cos(t_orb * 0.39), 330.0 * sin(t_orb * 0.39))
					_move(target_pos - p.global_position)

					var alive_n: int = 0
					var near_n: int = 0
					var can_hit: bool = false
					var f_raw: Variant = p.get("_targeted_fragment")
					var f_tgt: Node2D = (f_raw as Node2D) if is_instance_valid(f_raw) else null
					for en in get_nodes_in_group(&"enemies"):
						if not is_instance_valid(en) or bool(en.get("is_dead")):
							continue
						alive_n += 1
						var ep: Vector2 = (en as Node2D).global_position
						if p.global_position.distance_to(ep) < 200.0:
							near_n += 1
						if f_tgt != null and is_instance_valid(f_tgt) and f_tgt.global_position.distance_to(ep) < 114.0:
							can_hit = true

					# Check identical trigger condition inside W5 44-56s
					if t0_hit < 0.0 and et >= 44.0 and et < 56.0 and float(p.get("_detonate_cd_timer")) <= 0.0 and can_hit and near_n >= 1:
						t0_hit = et
						pre_pos = "(%.1f;%.1f)" % [p.global_position.x, p.global_position.y]
						pre_hp = float(p.get("hp"))
						hp_at_t0 = pre_hp
						pre_alive = alive_n
						pre_frags = get_nodes_in_group(&"fragments").size()
						pre_snapshots.append("%s|%.1f|%d|%d" % [pre_pos, pre_hp, pre_alive, pre_frags])
						if trigger_t0 < 0.0:
							trigger_t0 = t0_hit
						if branch == "detonate_now" and not fired_once:
							fired_once = true
							Input.action_press("detonate")

					if t0_hit >= 0.0 and et <= t0_hit + 3.05:
						near3_sum += float(near_n)
						near3_n += 1
						if near_n > near3_peak:
							near3_peak = near_n
					if t0_hit >= 0.0 and hp_after_3s < 0.0 and et >= t0_hit + 3.0:
						hp_after_3s = float(p.get("hp"))

				frames += 1
				await process_frame

			_release_all_inputs()
			if hp_after_3s < 0.0:
				hp_after_3s = float(p.get("hp"))
			var hp_lost_3s: float = (hp_at_t0 - hp_after_3s) if hp_at_t0 >= 0.0 else 0.0
			if _simulate_fail == "no_trigger":
				t0_hit = -1.0
				pre_snapshots.clear()
			var timed_out_c: bool = (frames >= 9500 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")))
			if timed_out_c:
				_record_failure("Causal timeout mode=%s seed=%d branch=%s" % [_mode, key, branch])
			var res_str: String = "TIMEOUT" if timed_out_c else ("NO_TRIGGER" if t0_hit < 0.0 else ("DEAD" if bool(_gs.get("is_game_over")) else "CLEAR"))
			var row: String = "%s,%d,%s,%.2f,%s,%.1f,%d,%d,%d,%.2f,%.1f,%.1f,%d,%d,%d,%.1f,%.3f,%s" % [
				_mode, key, branch, t0_hit, pre_pos, pre_hp, pre_alive, pre_frags,
				near3_peak, near3_sum / float(maxi(near3_n, 1)), hp_lost_3s,
				float(p.get("hp")), _det_starts, _chain_hits_map.size(), _det_kills, _det_dmg, _max_chain_dur, res_str
			]
			lines.append(row)
			branch_results[branch] = row
			print("CAUSAL_ROW ", row)

			g.queue_free()
			await _wait_frames(5)

		if pre_snapshots.size() == 2:
			var parity_ok: bool = (pre_snapshots[0] == pre_snapshots[1]) and (_simulate_fail != "parity")
			print("CAUSAL_PARITY seed=%d mode=%s match=%s s0=%s s1=%s" % [key, _mode, str(parity_ok), pre_snapshots[0], pre_snapshots[1]])
			if not parity_ok:
				_record_failure("CAUSAL_PARITY mismatch seed=%d mode=%s" % [key, _mode])
		else:
			print("CAUSAL_PARITY seed=%d mode=%s NO_TRIGGER count=%d" % [key, _mode, pre_snapshots.size()])
			_record_failure("NO_TRIGGER seed=%d mode=%s count=%d" % [key, _mode, pre_snapshots.size()])

	if _write_csv_fresh("causal_%s.csv" % _mode, header, lines):
		print("WROTE_CSV ", _out_dir.path_join("causal_%s.csv" % _mode), " rows=", lines.size())


func _run_group3_audit() -> void:
	_gs.call(&"reset_run")
	var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(g)
	current_scene = g
	await _wait_frames(3)
	var sp: Node2D = g.get_node("TestSpawner") as Node2D
	var p: Node2D = g.get_node("Player") as Node2D
	var ebox: Node = g.get_node("EnemiesContainer")
	sp.call(&"stop_wave")
	sp.set_process(false)
	p.set_process(false)
	p.set_physics_process(false)
	for wc in p.get_node("WeaponMount").get_children():
		wc.set_process(false)
	for en0 in ebox.get_children():
		en0.free()
	p.global_position = Vector2.ZERO
	var failures: int = 0
	var audit_lines: Array[String] = []

	# 1. W1-W3 trace hash identity across enable_late_wave_bursts false vs true
	for w in [1, 2, 3]:
		var hashes: Array[int] = []
		for toggle in [false, true]:
			for c in ebox.get_children(): c.free()
			_gs.set("is_intermission", false)
			_gs.set("is_game_over", false)
			_gs.set("is_victory", false)
			g.get_node("IntermissionUI/Overlay").visible = false
			_gs.set("enable_late_wave_bursts", toggle)
			sp.call(&"set_spawn_seed", 729)
			sp.call(&"start_wave", w, _make_balanced_port(w))
			var tr: int = 0
			var dur_f: int = int(float(sp.get("wave_duration")) * 60.0) - 1
			for j in range(dur_f):
				sp.call(&"_process", 1.0 / 60.0)
				for en in ebox.get_children():
					tr = hash([tr, en.position, en.data.color_type, en.is_elite, j])
					en.free()
			sp.call(&"stop_wave")
			hashes.append(tr)
		var ok: bool = (hashes[0] == hashes[1])
		if not ok: failures += 1
		var msg: String = "W1_3_PARITY wave=%d match=%s h0=%d h1=%d" % [w, str(ok), hashes[0], hashes[1]]
		print(msg)
		audit_lines.append(msg)

	# 2. Five port configs in W4 & W5 under current mode
	var ports: Array[Dictionary] = [
		{"name": "pure_red", "r": 1.0, "b": 0.0, "p": 0.0, "mult": 1.18, "affix": &"none", "elites": 0, "only": 1},
		{"name": "pure_blue", "r": 0.0, "b": 1.0, "p": 0.0, "mult": 1.16, "affix": &"none", "elites": 0, "only": 2},
		{"name": "pure_purple_overflow", "r": 0.0, "b": 0.0, "p": 1.0, "mult": 1.22, "affix": &"data_overflow", "elites": 0, "only": 3},
		{"name": "mixed_balanced", "r": 0.34, "b": 0.33, "p": 0.33, "mult": 1.0, "affix": &"none", "elites": 0, "only": 0},
		{"name": "high_bounty", "r": 0.34, "b": 0.33, "p": 0.33, "mult": 1.1, "affix": &"high_bounty", "elites": 2, "only": 0},
	]
	_gs.set("enable_late_wave_bursts", _mode == "C")
	for w in [4, 5]:
		var cap_lim: int = 55 if w == 4 else 70
		var base_elites: int = 1 if w == 4 else 2
		for pd in ports:
			for c in ebox.get_children(): c.free()
			_gs.set("is_intermission", false)
			_gs.set("is_game_over", false)
			_gs.set("is_victory", false)
			g.get_node("IntermissionUI/Overlay").visible = false
			var port: Resource = load("res://resources/ports/PortNodeData.gd").new()
			port.set("port_name", String(pd["name"]))
			port.set("red_ratio", float(pd["r"]))
			port.set("blue_ratio", float(pd["b"]))
			port.set("purple_ratio", float(pd["p"]))
			port.set("danger_level", "高危" if int(pd["elites"]) > 0 else "警告")
			port.set("spawn_rate_mult", float(pd["mult"]))
			port.set("affix_id", pd["affix"])
			port.set("extra_elites", int(pd["elites"]))
			sp.call(&"set_spawn_seed", 729)
			sp.call(&"start_wave", w, port)
			var total_n: int = 0
			var elites_n: int = 0
			var cross_n: int = 0
			var peak_cap: int = 0
			var min_dist: float = 99999.0
			var dur_f: int = int(float(sp.get("wave_duration")) * 60.0)
			for j in range(dur_f):
				sp.call(&"_process", 1.0 / 60.0)
				var pending_arr: Array = sp.get("_pending_spawns")
				peak_cap = maxi(peak_cap, ebox.get_child_count() + pending_arr.size())
				for entry in pending_arr:
					var dd: float = (entry["pos"] as Vector2).distance_to(p.global_position)
					if dd < min_dist: min_dist = dd
				# Drain spawned enemies every 3 frames so wave cap doesn't mask total budget
				if j % 3 == 0:
					for en in ebox.get_children():
						total_n += 1
						if bool(en.get("is_elite")): elites_n += 1
						if int(pd["only"]) != 0 and int(en.data.color_type) != int(pd["only"]):
							cross_n += 1
						en.free()
			for en in ebox.get_children():
				total_n += 1
				if bool(en.get("is_elite")): elites_n += 1
				if int(pd["only"]) != 0 and int(en.data.color_type) != int(pd["only"]):
					cross_n += 1
				en.free()
			var expected_elites: int = base_elites + int(pd["elites"])
			if StringName(pd["affix"]) == &"high_bounty":
				expected_elites = maxi(expected_elites, 2)
			var rem_pending: int = (sp.get("_pending_spawns") as Array).size()
			var rem_events: int = (sp.get("_late_events") as Array).size()
			var stats_str: String = str(sp.get("wave_spawn_stats")) if sp.get("wave_spawn_stats") != null else "{}"
			sp.call(&"stop_wave")
			var ok_port: bool = (cross_n == 0 and peak_cap <= cap_lim and min_dist >= 279.5 and elites_n >= expected_elites and rem_pending == 0 and rem_events == 0)
			if not ok_port: failures += 1
			var msg2: String = "PORT_AUDIT mode=%s w=%d port=%s ok=%s total=%d peak=%d/%d minDist=%.1f elites=%d/%d cross=%d remP=%d remE=%d stats=%s" % [
				_mode, w, String(pd["name"]), str(ok_port), total_n, peak_cap, cap_lim, min_dist, elites_n, expected_elites, cross_n, rem_pending, rem_events, stats_str
			]
			print(msg2)
			audit_lines.append(msg2)

	# 3. Wave stop mid-way clears pending/events
	_gs.set("is_intermission", false)
	_gs.set("is_game_over", false)
	_gs.set("is_victory", false)
	g.get_node("IntermissionUI/Overlay").visible = false
	sp.call(&"start_wave", 5, _make_balanced_port(5))
	for i in range(60 * 13):
		sp.call(&"_process", 1.0 / 60.0)
	sp.call(&"stop_wave")
	var mid_rem_p: int = (sp.get("_pending_spawns") as Array).size()
	var mid_rem_e: int = (sp.get("_late_events") as Array).size()
	var mid_ok: bool = (mid_rem_p == 0 and mid_rem_e == 0)
	if not mid_ok: failures += 1
	var mid_msg: String = "STOP_MID_WAVE ok=%s remP=%d remE=%d" % [str(mid_ok), mid_rem_p, mid_rem_e]
	print(mid_msg)
	audit_lines.append(mid_msg)

	var af: FileAccess = FileAccess.open(_out_dir.path_join("audit_%s.txt" % _mode), FileAccess.WRITE)
	if af != null:
		for al in audit_lines: af.store_line(al)
		if af.get_error() != OK:
			_record_failure("Audit file write error (err=%d)" % af.get_error())
		af.close()
	else:
		_record_failure("Failed to open audit file for write: %s" % _out_dir.path_join("audit_%s.txt" % _mode))

	g.queue_free()
	await _wait_frames(3)

	# 4. Holdout seeds (73, 101, 137) continuous W4->W5
	await _run_group_trials(HOLDOUT_SEEDS, "holdout", "holdout_%s.csv" % _mode)
	if _simulate_fail == "audit":
		failures += 1
	if failures > 0:
		_record_failure("GROUP3_AUDIT_FAILURES=%d" % failures)
	print("GROUP3_AUDIT_FAILURES=%d" % failures)


func _run() -> void:
	if not _parse_args():
		Engine.time_scale = 1.0
		paused = false
		quit(2)
		return
	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	_connect_signals()
	print("=== M3.2.1 WAVE45 AC START mode=%s group=%s out=%s ===" % [_mode, _group, _out_dir])

	if _group == "1" or _group == "all":
		await _run_group_trials(MAIN_SEEDS, "main", "waves_%s.csv" % _mode)
	if _group == "2" or _group == "all":
		await _run_group2_causal()
	if _group == "3" or _group == "all":
		await _run_group3_audit()

	if _write_samples and not _samples.is_empty():
		_write_csv_fresh("samples_%s_%s.csv" % [_mode, _group], "mode,group,strategy,seed,wave,time,alive,near,hp,shield", _samples)

	print("=== M3.2.1 WAVE45 AC DONE mode=%s group=%s failures=%d ===" % [_mode, _group, _script_failures.size()])
	_release_all_inputs()
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _script_failures.is_empty() else 1)
