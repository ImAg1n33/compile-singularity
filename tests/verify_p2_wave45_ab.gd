extends SceneTree

# P2-11 Wave 4 & Wave 5 A/B Pace Comparison
# Deterministic fixed-step simulation (dt = 1/60s, sampled every 6 frames = 0.1s)
# Compares enable_late_wave_bursts = false (baseline) vs true (structured bursts)
# Strategies: extreme_blue_no_detonate, active_detonate, fixed_orbit_no_detonate
# Seeds: 17, 31, 59

const DT: float = 1.0 / 60.0
const SAMPLE_EVERY: int = 6 # 0.1s
const SEEDS: Array[int] = [17, 31, 59]


func _init() -> void:
	call_deferred("_run_ab")


func _make_balanced_port(wave_idx: int) -> Resource:
	var p: Resource = load("res://resources/ports/PortNodeData.gd").new()
	p.set("port_name", "均衡对照 W%d" % wave_idx)
	p.set("red_ratio", 0.34)
	p.set("blue_ratio", 0.33)
	p.set("purple_ratio", 0.33)
	p.set("danger_level", "警告")
	p.set("spawn_rate_mult", 1.0)
	p.set("affix_id", &"none")
	p.set("extra_elites", 0)
	return p


func _clear_arena(main_node: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in main_node.get_node("ProjectilesContainer").get_children():
		c.free()
	for c in main_node.get_node("VFXContainer").get_children():
		c.free()


func _step_world(main_node: Node2D, player: Node2D, spawner: Node2D, strat: StringName, t: float, dt: float) -> void:
	# Compute desired movement direction (8-direction normalized)
	var target_pos: Vector2 = Vector2(505.0 * cos(0.39 * t), 330.0 * sin(0.39 * t))
	var to_t: Vector2 = target_pos - player.global_position
	var dir_x: float = 0.0
	var dir_y: float = 0.0
	if absf(to_t.x) > 12.0:
		dir_x = signf(to_t.x)
	if absf(to_t.y) > 12.0:
		dir_y = signf(to_t.y)
	var move_dir: Vector2 = Vector2(dir_x, dir_y).normalized()
	player.global_position += move_dir * float(player.get("current_move_speed")) * dt
	var half: Vector2 = Vector2(860.0, 560.0)
	player.global_position.x = clampf(player.global_position.x, -half.x, half.x)
	player.global_position.y = clampf(player.global_position.y, -half.y, half.y)

	# Invuln / cooldown ticks
	var inv: float = float(player.get("_invuln_timer"))
	if inv > 0.0:
		player.set("_invuln_timer", maxf(inv - dt, 0.0))
	var dcd: float = float(player.get("_detonate_cd_timer"))
	if dcd > 0.0:
		player.set("_detonate_cd_timer", maxf(dcd - dt, 0.0))

	# Spawner tick
	spawner.call(&"_process", dt)

	# Weapon tick (real auto-aim & damage)
	var wm: Node2D = player.get_node("WeaponMount") as Node2D
	if wm.get_child_count() > 0:
		var w: Node = wm.get_child(wm.get_child_count() - 1)
		if is_instance_valid(w) and w.has_method(&"_process"):
			w.call(&"_process", dt)

	# Active detonation strategy: detonate when >= 2 enemies inside 200px and fragment available
	if strat == &"active_detonate" and float(player.get("_detonate_cd_timer")) <= 0.0:
		var near_enemies: int = 0
		for e in get_nodes_in_group(&"enemies"):
			if is_instance_valid(e) and not bool(e.get("is_dead")):
				if (e as Node2D).global_position.distance_to(player.global_position) <= 230.0:
					near_enemies += 1
		if near_enemies >= 2:
			var f_near: Node2D = player.call(&"_find_nearest_fragment", 320.0) as Node2D
			if f_near != null and is_instance_valid(f_near):
				# Immediate deterministic chain evaluation (mirrors trigger_detonation without async timer drift)
				_trigger_sync_detonate_chain(f_near, player)

	# Step enemies (AI + contact damage)
	for e in get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dead")):
			continue
		var en: Node2D = e as Node2D
		en.call(&"_physics_process", dt)
		if is_instance_valid(en) and not bool(en.get("is_dead")):
			var e_rad: float = float(en.get("body_radius"))
			if en.global_position.distance_to(player.global_position) <= e_rad + 18.0:
				player.call(&"take_damage", float(en.call(&"get_contact_damage")))

	# Step enemy bullets
	for b in get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(b):
			continue
		var bn: Node2D = b as Node2D
		bn.call(&"_physics_process", dt)
		if is_instance_valid(bn) and bn.global_position.distance_to(player.global_position) <= 22.0:
			player.call(&"take_damage", float(bn.get("damage")))
			bn.queue_free()

	# Step fragments (guard/lifetime + pickup check)
	for f in main_node.get_node("FragmentsContainer").get_children():
		if not is_instance_valid(f):
			continue
		f.call(&"_process", dt)

	# Step player projectiles & debris
	for pr in main_node.get_node("ProjectilesContainer").get_children():
		if not is_instance_valid(pr):
			continue
		if pr.is_in_group(&"enemy_bullets"):
			continue
		if pr.has_method(&"_physics_process"):
			pr.call(&"_physics_process", dt)
		elif pr.has_method(&"_process"):
			pr.call(&"_process", dt)

	# Step VFX cleanup
	for vx in main_node.get_node("VFXContainer").get_children():
		if is_instance_valid(vx) and vx.has_method(&"_process"):
			vx.call(&"_process", dt)

	# Immediately free queued-free dead nodes so synchronous fixed-step matches real frame-by-frame spawning
	for e in get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and bool(e.get("is_dead")):
			e.free()
	for b in get_nodes_in_group(&"enemy_bullets"):
		if is_instance_valid(b) and b.is_queued_for_deletion():
			b.free()
	for f in main_node.get_node("FragmentsContainer").get_children():
		if is_instance_valid(f) and f.is_queued_for_deletion():
			f.free()
	for pr in main_node.get_node("ProjectilesContainer").get_children():
		if is_instance_valid(pr) and pr.is_queued_for_deletion():
			pr.free()
	for vx in main_node.get_node("VFXContainer").get_children():
		if is_instance_valid(vx) and vx.is_queued_for_deletion():
			vx.free()


var _cur_eff_det: int = 0
var _cur_det_kills: int = 0
var _cur_chain_hit: bool = false


func _trigger_sync_detonate_chain(start_frag: Node2D, player: Node2D) -> void:
	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")
	var frag_script: GDScript = load("res://scenes/objects/DataFragment.gd") as GDScript
	var eff_cd: float = float(player.call(&"get_effective_detonate_cooldown"))
	player.set("_detonate_cd_timer", eff_cd)

	var queue: Array[Node2D] = [start_frag]
	var visited: Dictionary = {start_frag.get_instance_id(): true}
	var chain_count: int = 0
	var any_hit: bool = false
	var eff_rad: float = 115.0 * float(gs.call(&"get_explosion_radius_mult"))
	var eff_dmg: float = 50.0 * float(gs.call(&"get_explosion_damage_mult"))
	var eff_chain_r: float = float(gs.call(&"get_effective_chain_radius"))

	while not queue.is_empty():
		var cur: Node2D = queue.pop_front()
		if not is_instance_valid(cur) or bool(cur.get("is_detonating")):
			continue
		chain_count += 1
		var orig: Vector2 = cur.global_position
		var l_mult: float = 1.4 if bool(cur.get("is_large")) else 1.0
		var r_sq: float = (eff_rad * l_mult) * (eff_rad * l_mult)
		cur.set("is_detonating", true)
		for en in get_nodes_in_group(&"enemies"):
			if is_instance_valid(en) and not bool(en.get("is_dead")):
				if (en as Node2D).global_position.distance_squared_to(orig) <= r_sq:
					any_hit = true
					var was_alive: bool = not bool(en.get("is_dead"))
					en.call(&"take_damage", eff_dmg, Vector2.ZERO, &"explosion")
					if was_alive and (not is_instance_valid(en) or bool(en.get("is_dead"))):
						_cur_det_kills += 1
		var nbs: Array[Node2D] = frag_script.find_chain_neighbors(cur, get_nodes_in_group(&"fragments"), eff_chain_r)
		for nb in nbs:
			var nid: int = nb.get_instance_id()
			if not visited.has(nid):
				visited[nid] = true
				queue.append(nb)
		bus.fragment_chain_exploded.emit(chain_count, orig)
		cur.queue_free()

	if any_hit:
		_cur_eff_det += 1


func _run_single_trial(main_node: Node2D, bursts_enabled: bool, strat: StringName, seed_val: int) -> Dictionary:
	var gs: Node = root.get_node("GameState")
	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var player: Node2D = main_node.get_node("Player") as Node2D

	gs.call(&"reset_run")
	_clear_arena(main_node)
	gs.set("enable_late_wave_bursts", bursts_enabled)
	var form_path: String = "res://resources/forms/form_blue_t2.tres"
	if strat == &"active_detonate":
		form_path = "res://resources/forms/form_red_purple_t2.tres"
	elif strat == &"fixed_orbit_no_detonate":
		form_path = "res://resources/forms/form_blue_t2.tres"
	var form_res: Resource = load(form_path)
	gs.set("current_tier", 2)
	gs.set("current_form", form_res)
	player.call(&"apply_form", form_res, false)
	player.set("hp", float(player.get("max_hp")))
	player.set("overload_shield", 0.0)
	player.set("_invuln_timer", 0.0)
	player.set("_detonate_cd_timer", 0.0)
	player.global_position = Vector2(505.0, 0.0)

	# Pause automatic ticking on player/spawner so our fixed-step loop drives them cleanly
	spawner.set_process(false)
	player.set_process(false)
	player.set_physics_process(false)
	var wm: Node2D = player.get_node("WeaponMount") as Node2D
	for c in wm.get_children():
		c.set_process(false)

	var total_spawned: int = 0
	var peak_alive: int = 0
	var samples: int = 0
	var zero_samples: int = 0
	var first_hurt_t: float = -1.0
	var global_t: float = 0.0
	var init_hp: float = float(player.get("hp"))
	var w4_peak: int = 0
	var w5_push_sum: float = 0.0
	var w5_push_n: int = 0
	var w5_rec_sum: float = 0.0
	var w5_rec_n: int = 0
	_cur_eff_det = 0
	_cur_det_kills = 0
	var died: bool = false

	for wave_idx in [4, 5]:
		if died:
			break
		_clear_arena(main_node)
		spawner.call(&"set_spawn_seed", seed_val * 100 + wave_idx)
		spawner.call(&"start_wave", wave_idx, _make_balanced_port(wave_idx))
		var dur: float = 55.0 if wave_idx == 4 else 60.0
		var steps: int = int(roundf(dur / DT))
		var wave_t: float = 0.0
		for s in range(steps):
			_step_world(main_node, player, spawner, strat, global_t, DT)
			wave_t += DT
			global_t += DT
			if first_hurt_t < 0.0 and float(player.get("hp")) < init_hp - 0.1:
				first_hurt_t = global_t
			if s % SAMPLE_EVERY == 0:
				var alive: int = 0
				for e in get_nodes_in_group(&"enemies"):
					if is_instance_valid(e) and not bool(e.get("is_dead")):
						alive += 1
				samples += 1
				if alive == 0:
					zero_samples += 1
				if alive > peak_alive:
					peak_alive = alive
				if wave_idx == 4 and alive > w4_peak:
					w4_peak = alive
				if wave_idx == 5:
					if (wave_t >= 12.0 and wave_t < 20.0) or (wave_t >= 43.0 and wave_t < 56.0):
						w5_push_sum += float(alive)
						w5_push_n += 1
					elif wave_t >= 36.0 and wave_t < 43.0:
						w5_rec_sum += float(alive)
						w5_rec_n += 1
			if float(player.get("hp")) <= 0.0:
				died = true
				break
			if not bool(spawner.get("_wave_active")):
				break
		total_spawned += int(spawner.get("total_spawned_this_wave"))

	var zero_pct: float = (100.0 * float(zero_samples) / float(maxi(samples, 1)))
	return {
		"burst": bursts_enabled,
		"strat": String(strat),
		"seed": seed_val,
		"spawned": total_spawned,
		"peak_alive": peak_alive,
		"w4_peak": w4_peak,
		"w5_push_avg": w5_push_sum / float(maxi(w5_push_n, 1)),
		"w5_rec_avg": w5_rec_sum / float(maxi(w5_rec_n, 1)),
		"zero_pct": zero_pct,
		"first_hurt": first_hurt_t,
		"eff_det": _cur_eff_det,
		"det_kills": _cur_det_kills,
		"end_hp": float(player.get("hp")),
		"result": "DEAD" if died else "CLEAR",
	}


func _run_ab() -> void:
	print("=== P2-11 WAVE 4/5 A/B COMPARISON START (dt=1/60s, sample=0.1s) ===")
	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame
	main_node.get_node("TestSpawner").call(&"stop_wave")
	_clear_arena(main_node)
	seed(42)

	var strategies: Array[StringName] = [&"extreme_blue_no_detonate", &"active_detonate", &"fixed_orbit_no_detonate"]
	var rows: Array[Dictionary] = []

	for mode in [false, true]:
		for strat in strategies:
			for sd in SEEDS:
				var r: Dictionary = _run_single_trial(main_node, mode, strat, sd)
				rows.append(r)
				print("MODE=%s | STRAT=%-24s | SEED=%2d | SPAWN=%3d | PEAK=%2d (W4=%2d) | W5_PUSH=%.1f REC=%.1f | ZERO=%.1f%% | HURT=%.1fs | EFF_DET=%2d (K=%2d) | END_HP=%5.1f | %s" % [
					"BURST" if bool(r["burst"]) else "BASE ",
					String(r["strat"]),
					int(r["seed"]),
					int(r["spawned"]),
					int(r["peak_alive"]),
					int(r["w4_peak"]),
					float(r["w5_push_avg"]),
					float(r["w5_rec_avg"]),
					float(r["zero_pct"]),
					float(r["first_hurt"]),
					int(r["eff_det"]),
					int(r["det_kills"]),
					float(r["end_hp"]),
					String(r["result"]),
				])

	print("=== P2-11 A/B COMPARISON COMPLETE (%d trials) ===" % rows.size())
	Engine.time_scale = 1.0
	quit(0)
