extends SceneTree

# M3.2.1 P1-01 W5 Locked-Input Causal Relief & Encounter Timing Diagnostics
# Separates:
#   --protocol=historical : reproduces M3.2 timing (44-56s, near>=1, tgt<114px)
#   --protocol=formal     : scans W5 44/48/52s telegraph..+2.45s frame-by-frame for FIRST legal opportunity:
#                           cd<=0, lock<=0, near200>=2, nearest detonatable frag has >=1 same-color neighbor,
#                           target or 1st-hop neighbor effective blast radius covers >=1 alive enemy.
#   --hitstop=isolated    : [MECHANISM_HITSTOP_ISOLATED] disconnects wall-clock hitstop for deterministic parity.
#   --hitstop=normal      : keeps real hitstop active.
# Usage:
#   godot --headless --fixed-fps 60 --script res://tests/verify_m321_w5_causal.gd -- --mode=C --protocol=formal --hitstop=isolated --seeds=17,31,59 --tag=C480 --out=<dir>

var _data_fragment_script: GDScript = null

var _mode: String = "C"
var _protocol: String = "formal"
var _hitstop_mode: String = "isolated"
var _tag: String = "C480"
var _out_dir: String = ""
var _seeds: Array[int] = [17, 31, 59]

var _gs: Node = null
var _bus: Node = null
var _pops: int = 0
var _kills: int = 0
var _exp_hits: int = 0
var _picked: int = 0
var _p03_heal: float = 0.0
var _consumed_frags: int = 0
var _first_popped_pos: Variant = null
var _chain_end_t: float = -1.0
var _script_failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _parse_args() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			_mode = a.substr(7).to_upper()
		elif a.begins_with("--protocol="):
			_protocol = a.substr(11).to_lower()
		elif a.begins_with("--hitstop="):
			_hitstop_mode = a.substr(10).to_lower()
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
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
	if _protocol != "historical" and _protocol != "formal":
		printerr("ERROR: --protocol must be historical or formal")
		return false
	if _hitstop_mode != "isolated" and _hitstop_mode != "normal":
		printerr("ERROR: --hitstop must be isolated or normal")
		return false
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://m3_2_1_w5")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	return true


func _orbit(v: Vector2) -> void:
	var h: Vector2 = v.normalized()
	for pair in [["move_up", -h.y], ["move_down", h.y], ["move_right", h.x], ["move_left", -h.x]]:
		if float(pair[1]) > 0.382:
			Input.action_press(String(pair[0]))
		else:
			Input.action_release(String(pair[0]))


func _release_all() -> void:
	for act in ["move_up", "move_down", "move_right", "move_left", "detonate"]:
		Input.action_release(act)


func _inputs() -> Array[bool]:
	return [
		Input.is_action_pressed("move_up"),
		Input.is_action_pressed("move_down"),
		Input.is_action_pressed("move_right"),
		Input.is_action_pressed("move_left"),
	]


func _near200(p: Node2D) -> int:
	var n: int = 0
	for e in get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and not bool(e.get("is_dead")) and (e as Node2D).global_position.distance_to(p.global_position) < 200.0:
			n += 1
	return n


func _enemy_distances_from(origin: Vector2) -> Array[float]:
	var ds: Array[float] = []
	for e in get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and not bool(e.get("is_dead")):
			ds.append(snappedf((e as Node2D).global_position.distance_to(origin), 0.1))
	ds.sort()
	return ds


func _open_escape_dirs(p: Node2D, clearance: float = 160.0) -> int:
	var open_cnt: int = 0
	var half: Vector2 = Vector2(850.0, 550.0)
	for i in range(8):
		var dir: Vector2 = Vector2.from_angle(float(i) * PI / 4.0)
		var probe: Vector2 = p.global_position + dir * clearance
		if absf(probe.x) > half.x or absf(probe.y) > half.y:
			continue
		var blocked: bool = false
		for e in get_nodes_in_group(&"enemies"):
			if not is_instance_valid(e) or bool(e.get("is_dead")):
				continue
			var ep: Vector2 = (e as Node2D).global_position
			var rel: Vector2 = ep - p.global_position
			var proj: float = rel.dot(dir)
			if proj > 0.0 and proj < clearance + 60.0 and absf(rel.cross(dir)) < 75.0:
				blocked = true
				break
		if not blocked:
			open_cnt += 1
	return open_cnt


func _scan_target(p: Node2D) -> Dictionary:
	# Uses exact Player._find_nearest_fragment(320.0) & DataFragment.find_chain_neighbors & effective blast radius
	var f: Node2D = p.call(&"_find_nearest_fragment", 320.0) as Node2D
	if f == null or not is_instance_valid(f) or not bool(f.call(&"can_be_detonated")):
		return {"valid": false, "frag": null, "pos": null, "color": -1, "neighbors": 0, "formal_hit": false, "hist_hit": false}
	var all_frags: Array[Node] = get_nodes_in_group(&"fragments")
	var eff_chain_r: float = float(_gs.call(&"get_effective_chain_radius"))
	if _data_fragment_script == null:
		_data_fragment_script = load("res://scenes/objects/DataFragment.gd") as GDScript
	var nbs: Array[Node2D] = _data_fragment_script.find_chain_neighbors(f, all_frags, eff_chain_r)
	var nb_count: int = nbs.size()
	var chain_frags: Array[Node2D] = nbs.duplicate()
	chain_frags.append(f)
	var formal_hit: bool = false
	var hist_hit: bool = false
	var rad_mult: float = float(_gs.call(&"get_explosion_radius_mult"))
	for e in get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dead")):
			continue
		var ep: Vector2 = (e as Node2D).global_position
		if ep.distance_to(f.global_position) < 114.0:
			hist_hit = true
		for af in chain_frags:
			var r: float = 115.0 * rad_mult * (1.4 if bool(af.get("is_large")) else 1.0)
			if ep.distance_to(af.global_position) <= r:
				formal_hit = true
				break
	return {
		"valid": true,
		"frag": f,
		"pos": [snappedf(f.global_position.x, 0.1), snappedf(f.global_position.y, 0.1)],
		"color": int(f.get("color_type")),
		"neighbors": nb_count,
		"formal_hit": formal_hit,
		"hist_hit": hist_hit,
	}


func _snapshot(sp: Node2D, p: Node2D) -> Array:
	var f: Node2D = p.call(&"_find_nearest_fragment", 320.0) as Node2D
	var payload: Array = [
		float(sp.get("wave_elapsed")),
		p.global_position,
		float(p.get("hp")),
		float(p.get("overload_shield")),
		float(p.get_node("WeaponMount").get_child(-1).get("_cooldown")),
		float(p.get("_detonate_cd_timer")),
		int(_gs.get("overload_progress")),
		f.global_position if is_instance_valid(f) else null,
		int(sp.get("_spawn_rng").state),
	]
	for e in get_nodes_in_group(&"enemies"):
		payload.append([(e as Node2D).global_position, e.get("velocity"), float(e.get("hp")), bool(e.get("is_dead"))])
	for a in get_nodes_in_group(&"fragments"):
		payload.append([(a as Node2D).global_position, int(a.get("color_type")), bool(a.get("is_primed")), bool(a.get("is_being_absorbed")), bool(a.get("is_detonating"))])
	for s in sp.get("_pending_spawns"):
		payload.append([s["pos"], float(s["time"]), bool(s["elite"]), int(s["data"].color_type)])
	return payload


func _run_branch(key: int, det: bool, locked_inputs: Array, wave_t2: float) -> Dictionary:
	seed(key)
	_gs.call(&"reset_run")
	_gs.set("enable_late_wave_bursts", _mode == "C")
	var g: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(g)
	current_scene = g
	if _hitstop_mode == "isolated" and _bus.hitstop_requested.is_connected(Callable(g, &"_on_hitstop_requested")):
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
	for i in range(4):
		await process_frame

	seed(key * 100 + 5)
	sp.call(&"set_spawn_seed", key * 100 + 5)
	var port: Resource = _gs.call(&"make_balanced_port", "paired_w5", "安全")
	port.set("spawn_rate_mult", 1.0)
	port.set("affix_id", &"none")
	port.set("extra_elites", 0)
	sp.call(&"start_wave", 5, port)
	await process_frame

	# Diagnostics: record burst windows (use actual event schedule)
	var burst_times: Array[float] = [44.0, wave_t2, 52.0]
	var burst_actual_spawn_t: Array[float] = [44.45, wave_t2 + 0.45, 52.45]
	var burst_first_near_t: Array[float] = [-1.0, -1.0, -1.0]
	var next_event_after_chain_near_t: float = -1.0

	_pops = 0
	_kills = 0
	_exp_hits = 0
	_picked = 0
	_p03_heal = 0.0
	_consumed_frags = 0
	_first_popped_pos = null
	_chain_end_t = -1.0

	var ns: float = 0.0
	var anchor: float = -1.0
	var pre_snap: Array = []
	var expected_frag_pos: Variant = null
	var expected_frag_info: Dictionary = {}
	var blast_enemy_dists_player: Array[float] = []
	var blast_enemy_dists_frag: Array[float] = []
	var escape_at_anchor: int = -1
	var escape_after_chain: int = -1
	var windows_seen: Array = []
	var frames_arr: Array = []
	var old_inv: float = 0.0
	var old_shield: float = 0.0
	var actual_hurts: int = 0
	var shield_absorbed: float = 0.0
	var dead_flag: bool = false

	while float(sp.get("wave_elapsed")) < 58.2 and not bool(_gs.get("is_game_over")):
		var et: float = float(sp.get("wave_elapsed"))
		Input.action_release("detonate")

		# Track first time after each late burst that near200 >= 1
		var near_now: int = _near200(p)
		for bi in range(3):
			if burst_first_near_t[bi] < 0.0 and et >= burst_actual_spawn_t[bi] and near_now >= 1:
				burst_first_near_t[bi] = snappedf(et, 0.001)
		if _chain_end_t >= 0.0 and next_event_after_chain_near_t < 0.0 and et > _chain_end_t + 0.05 and near_now >= 1:
			next_event_after_chain_near_t = snappedf(et, 0.001)
		if _chain_end_t >= 0.0 and escape_after_chain < 0 and et >= _chain_end_t:
			escape_after_chain = _open_escape_dirs(p)

		var due: bool = (et >= ns)
		if due:
			ns += 0.1
			var t_orb: float = et + 55.0
			_orbit(Vector2(505.0 * cos(t_orb * 0.39), 330.0 * sin(t_orb * 0.39)) - p.global_position)

		if anchor < 0.0 and et >= 44.0 and et < 56.0:
			var in_window: bool = (
				(et >= 44.0 and et < 46.45) or
				(et >= wave_t2 and et < wave_t2 + 2.45) or
				(et >= 52.0 and et < 54.45)
			)
			var scan: Dictionary = _scan_target(p)
			var can_fire: bool = (float(p.get("_detonate_cd_timer")) <= 0.0 and float(p.get("_detonate_input_lock_timer")) <= 0.0)
			if in_window and near_now >= 2:
				windows_seen.append([snappedf(et, 0.001), near_now, int(scan["neighbors"]), bool(scan["formal_hit"])])

			var trigger: bool = false
			if _protocol == "formal":
				trigger = (in_window and can_fire and near_now >= 2 and bool(scan["valid"]) and int(scan["neighbors"]) >= 1 and bool(scan["formal_hit"]))
			else:
				if due:
					trigger = (can_fire and near_now >= 1 and bool(scan["valid"]) and bool(scan["hist_hit"]))

			if trigger:
				anchor = et
				pre_snap = _snapshot(sp, p)
				expected_frag_pos = scan["pos"]
				expected_frag_info = {"color": scan["color"], "neighbors": scan["neighbors"], "formal_hit": scan["formal_hit"], "hist_hit": scan["hist_hit"]}
				blast_enemy_dists_player = _enemy_distances_from(p.global_position)
				if scan["frag"] != null and is_instance_valid(scan["frag"]):
					blast_enemy_dists_frag = _enemy_distances_from((scan["frag"] as Node2D).global_position)
				escape_at_anchor = _open_escape_dirs(p)
				if det:
					Input.action_press("detonate")

		if anchor >= 0.0:
			if det and frames_arr.size() < locked_inputs.size():
				var exp_in: Array = locked_inputs[frames_arr.size()]
				for ii in range(4):
					var act: String = ["move_up", "move_down", "move_right", "move_left"][ii]
					if bool(exp_in[ii]):
						Input.action_press(act)
					else:
						Input.action_release(act)
			var cur_inv: float = float(p.get("_invuln_timer"))
			var cur_sh: float = float(p.get("overload_shield"))
			if frames_arr.size() > 0 and cur_inv > old_inv + 0.05:
				actual_hurts += 1
				if cur_sh < old_shield:
					shield_absorbed += (old_shield - cur_sh)
			old_inv = cur_inv
			old_shield = cur_sh
			frames_arr.append([
				snappedf(et - anchor, 0.0001),
				near_now,
				snappedf(float(p.get("hp")), 0.001),
				snappedf(cur_sh, 0.001),
				snappedf(cur_inv, 0.001),
				snappedf(p.global_position.x, 0.01),
				snappedf(p.global_position.y, 0.01),
				_inputs(),
				_pops,
				_kills,
				_exp_hits,
				_picked,
				actual_hurts,
				_consumed_frags,
				snappedf(_p03_heal, 0.01),
			])
			if frames_arr.size() >= 181:
				break

		await process_frame

	dead_flag = bool(_gs.get("is_game_over"))
	_release_all()
	g.queue_free()
	for i in range(5):
		await process_frame

	return {
		"seed": key,
		"det": det,
		"anchor": anchor,
		"pre_snap": pre_snap,
		"expected_frag_pos": expected_frag_pos,
		"expected_frag_info": expected_frag_info,
		"actual_first_pop_pos": _first_popped_pos,
		"blast_dists_player": blast_enemy_dists_player.slice(0, 8),
		"blast_dists_frag": blast_enemy_dists_frag.slice(0, 8),
		"escape_at_anchor": escape_at_anchor,
		"escape_after_chain": escape_after_chain,
		"burst_times": burst_times,
		"burst_first_near_t": burst_first_near_t,
		"chain_end_t": _chain_end_t,
		"next_near_after_chain_t": next_event_after_chain_near_t,
		"dead": dead_flag,
		"shield_absorbed": snappedf(shield_absorbed, 0.01),
		"windows_seen_count": windows_seen.size(),
		"frames": frames_arr,
	}


func _longest_reduction(hold_frames: Array, det_frames: Array) -> int:
	var best: int = 0
	var cur: int = 0
	var n: int = mini(hold_frames.size(), det_frames.size())
	for i in range(n):
		if int(hold_frames[i][1]) - int(det_frames[i][1]) >= 2:
			cur += 1
			if cur > best:
				best = cur
		else:
			cur = 0
	return best


func _run() -> void:
	if not _parse_args():
		quit(2)
		return
	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	_bus.fragment_chain_exploded.connect(func(idx: int, pt: Vector2) -> void:
		_pops += 1
		_consumed_frags += 1
		if idx == 1 and _first_popped_pos == null:
			_first_popped_pos = [snappedf(pt.x, 0.1), snappedf(pt.y, 0.1)]
		_chain_end_t = float(_gs.get("elapsed_time"))
	)
	_bus.enemy_killed.connect(func(_e: Node2D, _c: int, s: StringName) -> void:
		if s == &"explosion": _kills += 1
	)
	_bus.damage_dealt.connect(func(_e: Node2D, _d: float, s: StringName) -> void:
		if s == &"explosion": _exp_hits += 1
	)
	_bus.fragment_absorbed.connect(func(_c: int, v: int) -> void: _picked += v)

	# Read active 2nd wave burst time from TestSpawner C plan (single-variable probe support)
	var tmp_sp: Node2D = (load("res://scenes/main/TestSpawner.gd") as GDScript).new() as Node2D
	tmp_sp.call(&"_build_late_wave_c_plan", 5)
	var wave_t2: float = 48.0
	for ev in tmp_sp.get("_late_events"):
		var etv: float = float(ev["time"])
		if etv > 45.0 and etv < 51.0:
			wave_t2 = etv
			break
	tmp_sp.free()

	var hitstop_tag: String = "MECHANISM_HITSTOP_ISOLATED" if _hitstop_mode == "isolated" else "NORMAL_HITSTOP"
	print("=== M3.2.1 W5 CAUSAL START tag=%s mode=%s protocol=%s [%s] wave_t2=%.2f seeds=%s ===" % [_tag, _mode, _protocol, hitstop_tag, wave_t2, str(_seeds)])

	var csv_header: String = "tag,mode,protocol,hitstop,wave_t2,seed,status,anchor_s,state_eq,movement_diff,frag_match,near_t0,expected_nb,hold_hp,det_hp,hold_shield,det_shield,hold_hurts,det_hurts,det_pops,det_kills,det_exp_hits,det_consumed,hold_picked,det_picked,det_shield_abs,longest_ge2_frames,longest_ge2_s,escape_anchor,escape_after,chain_end_s,next_near_s,relief_pass"
	var csv_rows: Array[String] = []
	var json_bundle: Array = []

	for key in _seeds:
		var hold_res: Dictionary = await _run_branch(key, false, [], wave_t2)
		if float(hold_res["anchor"]) < 0.0:
			var row_nt: String = "%s,%s,%s,%s,%.2f,%d,NO_TRIGGER,-1,false,0,false,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,-1,-1,false" % [_tag, _mode, _protocol, _hitstop_mode, wave_t2, key]
			csv_rows.append(row_nt)
			print("W5_CAUSAL_ROW ", row_nt)
			json_bundle.append({"seed": key, "status": "NO_TRIGGER", "hold": hold_res})
			continue

		var locked: Array = []
		for fr in hold_res["frames"]:
			locked.append(fr[7])
		var det_res: Dictionary = await _run_branch(key, true, locked, wave_t2)

		var state_eq: bool = (hold_res["pre_snap"] == det_res["pre_snap"])
		var hfs: Array = hold_res["frames"]
		var dfs: Array = det_res["frames"]
		var move_diff: int = 0
		var n_cmp: int = mini(hfs.size(), dfs.size())
		for i in range(n_cmp):
			if hfs[i][7] != dfs[i][7]:
				move_diff += 1
		var dur_f: int = _longest_reduction(hfs, dfs)
		var h_last: Array = hfs[-1]
		var d_last: Array = dfs[-1]
		var h_picked: int = int(h_last[11]) - int(hfs[0][11])
		var d_picked: int = int(d_last[11]) - int(dfs[0][11])
		var frag_match: bool = (det_res["actual_first_pop_pos"] != null and hold_res["expected_frag_pos"] != null and Vector2(det_res["actual_first_pop_pos"][0], det_res["actual_first_pop_pos"][1]).distance_to(Vector2(hold_res["expected_frag_pos"][0], hold_res["expected_frag_pos"][1])) < 2.0)

		var det_hits_val: int = int(d_last[10])
		var h_hurts: int = int(h_last[12])
		var d_hurts: int = int(d_last[12])
		var h_hp: float = float(h_last[2])
		var d_hp: float = float(d_last[2])
		var relief_pass: bool = (not bool(det_res["dead"]) and det_hits_val > 0 and d_hp >= h_hp and ((h_hurts - d_hurts >= 1) or dur_f >= 30))

		if not state_eq or move_diff != 0:
			_script_failures.append("Parity failure seed=%d state_eq=%s move_diff=%d" % [key, str(state_eq), move_diff])

		var row: String = "%s,%s,%s,%s,%.2f,%d,OK,%.3f,%s,%d,%s,%d,%d,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%d,%.4f,%d,%d,%.3f,%.3f,%s" % [
			_tag, _mode, _protocol, _hitstop_mode, wave_t2, key,
			float(hold_res["anchor"]), str(state_eq), move_diff, str(frag_match),
			int(hfs[0][1]), int(hold_res["expected_frag_info"].get("neighbors", 0)),
			h_hp, d_hp, float(h_last[3]), float(d_last[3]),
			h_hurts, d_hurts, int(d_last[8]), int(d_last[9]), det_hits_val, int(d_last[13]),
			h_picked, d_picked, float(det_res["shield_absorbed"]),
			dur_f, float(dur_f) / 60.0,
			int(det_res["escape_at_anchor"]), int(det_res["escape_after_chain"]),
			float(det_res["chain_end_t"]), float(det_res["next_near_after_chain_t"]),
			str(relief_pass)
		]
		csv_rows.append(row)
		print("W5_CAUSAL_ROW ", row)
		print("W5_DIAG seed=%d exp_frag=%s act_frag=%s burst_near=%s blast_d_player=%s blast_d_frag=%s" % [
			key, str(hold_res["expected_frag_pos"]), str(det_res["actual_first_pop_pos"]),
			str(hold_res["burst_first_near_t"]), str(hold_res["blast_dists_player"]), str(hold_res["blast_dists_frag"])
		])
		json_bundle.append({"seed": key, "status": "OK", "state_eq": state_eq, "move_diff": move_diff, "relief_pass": relief_pass, "hold": hold_res, "det": det_res})

	var csv_path: String = _out_dir.path_join("w5_causal_%s_%s.csv" % [_tag, _protocol])
	var fc: FileAccess = FileAccess.open(csv_path, FileAccess.WRITE)
	if fc != null:
		fc.store_line(csv_header)
		for r in csv_rows:
			fc.store_line(r)
		fc.close()
	else:
		_script_failures.append("Cannot write " + csv_path)

	var jp: String = _out_dir.path_join("w5_causal_%s_%s.json" % [_tag, _protocol])
	var fj: FileAccess = FileAccess.open(jp, FileAccess.WRITE)
	if fj != null:
		fj.store_string(JSON.stringify(json_bundle))
		fj.close()
	else:
		_script_failures.append("Cannot write " + jp)

	print("WROTE_W5_CAUSAL csv=%s json=%s failures=%d" % [csv_path, jp, _script_failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _script_failures.is_empty() else 1)
