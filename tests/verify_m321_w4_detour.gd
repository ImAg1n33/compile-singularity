extends SceneTree

# M3.2.1 P1-02 W4 Respite (40-44s) Resource Recovery Value Experiment
# Compares from IDENTICAL pre-40s state:
#   - fixed_orbit   : continuous elliptical orbit through W4
#   - active_detour : during 40-44s, detours to pick nearest safely reachable fragment (bounded detour time <= 2.5s),
#                     aborts if enemy enters < 120px, returns to orbit at 44s.
# Classifies every detour run into:
#   NO_REACHABLE_FRAG / OFF_ROUTE_TOO_FAR / UNSAFE_DETOUR / PICKUP_SUCCESS
# Usage:
#   godot --headless --fixed-fps 60 --script res://tests/verify_m321_w4_detour.gd -- --mode=C --seeds=17,31,59 --out=<dir>

var _mode: String = "C"
var _out_dir: String = ""
var _seeds: Array[int] = [17, 31, 59]
var _gs: Node = null
var _bus: Node = null

var _pick_by_color: Array[int] = [0, 0, 0, 0]
var _pick_total: int = 0


func _init() -> void:
	call_deferred("_run")


func _parse_args() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			_mode = a.substr(7).to_upper()
		elif a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--seeds="):
			_seeds.clear()
			for s in a.substr(8).split(","):
				if not s.strip_edges().is_empty():
					_seeds.append(int(s.strip_edges()))
	if _mode != "A" and _mode != "C":
		printerr("ERROR: --mode must be A or C")
		return false
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_2_1_w4")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	return true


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


func _release_all() -> void:
	_move(Vector2.ZERO)
	Input.action_release("detonate")


func _nearest_enemy_dist(pos: Vector2) -> float:
	var best: float = 99999.0
	for e in get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and not bool(e.get("is_dead")):
			var d: float = pos.distance_to((e as Node2D).global_position)
			if d < best:
				best = d
	return best


func _run_one(form_key: String, key: int, strategy: String) -> Dictionary:
	seed(key)
	_gs.call(&"reset_run")
	_gs.set("enable_late_wave_bursts", _mode == "C")
	var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(g)
	current_scene = g
	if _bus.hitstop_requested.is_connected(Callable(g, &"_on_hitstop_requested")):
		_bus.hitstop_requested.disconnect(Callable(g, &"_on_hitstop_requested"))
	Engine.time_scale = 1.0

	var p: Node2D = g.get_node("Player") as Node2D
	var sp: Node2D = g.get_node("TestSpawner") as Node2D
	sp.call(&"stop_wave")
	_gs.set("current_tier", 2)
	var form_path: String = "res://resources/forms/form_blue_t2.tres" if form_key == "extreme_blue" else "res://resources/forms/form_red_purple_t2.tres"
	var fres: Resource = load(form_path)
	_gs.set("current_form", fres)
	p.call(&"apply_form", fres, false)
	p.set("hp", float(p.get("max_hp")))
	p.set("_invuln_timer", 0.0)
	p.set("overload_shield", 0.0)
	p.global_position = Vector2(505.0, 0.0)
	for i in range(4):
		await process_frame

	seed(key * 100 + 4)
	sp.call(&"set_spawn_seed", key * 100 + 4)
	var port: Resource = _gs.call(&"make_balanced_port", "paired_w4", "安全")
	port.set("spawn_rate_mult", 1.0)
	port.set("affix_id", &"none")
	port.set("extra_elites", 0)
	sp.call(&"start_wave", 4, port)
	await process_frame

	_pick_by_color = [0, 0, 0, 0]
	_pick_total = 0

	var pre40_snap: Array = []
	var reachable_at_40: int = 0
	var off_route_cnt: int = 0
	var unsafe_cnt: int = 0
	var attempted_detour: bool = false
	var aborted_unsafe: bool = false
	var pick40_start: Array[int] = [0, 0, 0, 0]
	var pick40_end: Array[int] = [0, 0, 0, 0]
	var hits_40_44: int = 0
	var hits_44_51: int = 0
	var alive_44_51_sum: float = 0.0
	var near_44_51_sum: float = 0.0
	var n_44_51: int = 0
	var old_inv: float = 0.0
	var next_s: float = 0.0
	var frames: int = 0
	var detour_target: Node2D = null
	var detour_start_t: float = -1.0
	var spd: float = float(p.get("current_move_speed"))

	while frames < 9500 and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_intermission")):
		var et: float = float(sp.get("wave_elapsed"))
		var cur_inv: float = float(p.get("_invuln_timer"))
		if frames > 0 and cur_inv > old_inv + 0.05:
			if et >= 40.0 and et < 44.0:
				hits_40_44 += 1
			elif et >= 44.0 and et < 51.0:
				hits_44_51 += 1
		old_inv = cur_inv

		if pre40_snap.is_empty() and et >= 40.0:
			pick40_start = _pick_by_color.duplicate()
			pre40_snap = [snappedf(p.global_position.x, 0.1), snappedf(p.global_position.y, 0.1), snappedf(float(p.get("hp")), 0.1), get_nodes_in_group(&"enemies").size(), get_nodes_in_group(&"fragments").size()]
			# Count fragments in arena at 40s
			for f_n in get_nodes_in_group(&"fragments"):
				if not is_instance_valid(f_n) or bool(f_n.get("is_being_absorbed")) or bool(f_n.get("is_detonating")):
					continue
				var fp: Vector2 = (f_n as Node2D).global_position
				var d_p: float = p.global_position.distance_to(fp)
				var roundtrip_t: float = (d_p * 2.0) / maxf(spd, 1.0)
				if roundtrip_t > 2.5:
					off_route_cnt += 1
				elif _nearest_enemy_dist(fp) < 130.0:
					unsafe_cnt += 1
				else:
					reachable_at_40 += 1

		if pick40_end == [0, 0, 0, 0] and et >= 44.0:
			pick40_end = _pick_by_color.duplicate()

		if et >= next_s:
			next_s += 0.1
			var orbit_pos: Vector2 = Vector2(505.0 * cos(et * 0.39), 330.0 * sin(et * 0.39))
			var move_target: Vector2 = orbit_pos

			if strategy == "active_detour" and et >= 40.0 and et < 43.8:
				var need_new: bool = (detour_target == null or not is_instance_valid(detour_target) or bool(detour_target.get("is_being_absorbed")) or bool(detour_target.get("is_detonating")))
				if _nearest_enemy_dist(p.global_position) < 120.0 and attempted_detour:
					aborted_unsafe = true
					detour_target = null
				elif not need_new and (et - detour_start_t) > 2.5:
					detour_target = null
				elif need_new:
					var best_d: float = 99999.0
					var best_f: Node2D = null
					for f_n in get_nodes_in_group(&"fragments"):
						if not is_instance_valid(f_n) or bool(f_n.get("is_being_absorbed")) or bool(f_n.get("is_detonating")):
							continue
						var fp: Vector2 = (f_n as Node2D).global_position
						var d_p: float = p.global_position.distance_to(fp)
						if (d_p * 2.0) / maxf(spd, 1.0) <= 2.5 and _nearest_enemy_dist(fp) >= 130.0:
							if d_p < best_d:
								best_d = d_p
								best_f = f_n as Node2D
					if best_f != null:
						detour_target = best_f
						detour_start_t = et
						attempted_detour = true
				if detour_target != null and is_instance_valid(detour_target):
					move_target = detour_target.global_position

			_move(move_target - p.global_position)

			if et >= 44.0 and et < 51.0:
				var al: int = 0
				var nr: int = 0
				for en in get_nodes_in_group(&"enemies"):
					if is_instance_valid(en) and not bool(en.get("is_dead")):
						al += 1
						if p.global_position.distance_to((en as Node2D).global_position) < 200.0:
							nr += 1
				alive_44_51_sum += float(al)
				near_44_51_sum += float(nr)
				n_44_51 += 1

		frames += 1
		await process_frame

	_release_all()
	var dr: int = pick40_end[1] - pick40_start[1]
	var db: int = pick40_end[2] - pick40_start[2]
	var dp: int = pick40_end[3] - pick40_start[3]
	var dtot: int = dr + db + dp
	var bucket: String = "FIXED_ORBIT"
	if strategy == "active_detour":
		if dtot > 0 and not aborted_unsafe:
			bucket = "PICKUP_SUCCESS"
		elif aborted_unsafe or (unsafe_cnt > 0 and reachable_at_40 == 0):
			bucket = "UNSAFE_DETOUR"
		elif off_route_cnt > 0 and reachable_at_40 == 0:
			bucket = "OFF_ROUTE_TOO_FAR"
		elif dtot > 0:
			bucket = "PICKUP_SUCCESS"
		else:
			bucket = "NO_REACHABLE_FRAG"

	var out: Dictionary = {
		"mode": _mode,
		"form": form_key,
		"seed": key,
		"strategy": strategy,
		"pre40_snap": pre40_snap,
		"bucket": bucket,
		"reachable_at_40": reachable_at_40,
		"off_route_at_40": off_route_cnt,
		"unsafe_at_40": unsafe_cnt,
		"pick_40_44_r": dr,
		"pick_40_44_b": db,
		"pick_40_44_p": dp,
		"pick_40_44_total": dtot,
		"hits_40_44": hits_40_44,
		"hits_44_51": hits_44_51,
		"alive_44_51_avg": snappedf(alive_44_51_sum / float(maxi(n_44_51, 1)), 0.01),
		"near_44_51_avg": snappedf(near_44_51_sum / float(maxi(n_44_51, 1)), 0.01),
		"end_hp": snappedf(float(p.get("hp")), 0.1),
		"end_shield": snappedf(float(p.get("overload_shield")), 0.1),
		"result": "DEAD" if bool(_gs.get("is_game_over")) else "CLEAR",
	}
	g.queue_free()
	for i in range(5):
		await process_frame
	return out


func _run() -> void:
	if not _parse_args():
		quit(2)
		return
	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	_bus.fragment_absorbed.connect(func(c: int, v: int) -> void:
		if c >= 0 and c < 4:
			_pick_by_color[c] += v
		_pick_total += v
	)

	var header: String = "mode,form,seed,strategy,pre40_parity,bucket,reachable_40,off_route_40,unsafe_40,pick_40_44_r,pick_40_44_b,pick_40_44_p,pick_40_44_total,hits_40_44,hits_44_51,alive_44_51_avg,near_44_51_avg,end_hp,end_shield,result"
	var rows: Array[String] = []
	for form_key in ["extreme_blue", "hammer"]:
		for key in _seeds:
			var r_orb: Dictionary = await _run_one(form_key, key, "fixed_orbit")
			var r_det: Dictionary = await _run_one(form_key, key, "active_detour")
			var parity_ok: bool = (r_orb["pre40_snap"] == r_det["pre40_snap"])
			for r in [r_orb, r_det]:
				var ln: String = "%s,%s,%d,%s,%s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%.1f,%.1f,%s" % [
					_mode, form_key, key, String(r["strategy"]), str(parity_ok), String(r["bucket"]),
					int(r["reachable_at_40"]), int(r["off_route_at_40"]), int(r["unsafe_at_40"]),
					int(r["pick_40_44_r"]), int(r["pick_40_44_b"]), int(r["pick_40_44_p"]), int(r["pick_40_44_total"]),
					int(r["hits_40_44"]), int(r["hits_44_51"]),
					float(r["alive_44_51_avg"]), float(r["near_44_51_avg"]),
					float(r["end_hp"]), float(r["end_shield"]), String(r["result"])
				]
				rows.append(ln)
				print("W4_DETOUR_ROW ", ln)

	var fp: String = _out_dir.path_join("w4_detour_%s.csv" % _mode)
	var fw: FileAccess = FileAccess.open(fp, FileAccess.WRITE)
	if fw != null:
		fw.store_line(header)
		for ln in rows:
			fw.store_line(ln)
		fw.close()
	print("WROTE_W4_DETOUR ", fp, " rows=", rows.size())
	Engine.time_scale = 1.0
	paused = false
	quit(0)
