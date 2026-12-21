extends SceneTree

var _failures: Array[String] = []
var _checks: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== ORIGIN BUGFIX & M2.5 CONVERGENCE VERIFICATION START ===")

	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var game_state: Node = root.get_node("GameState")
	var signal_bus: Node = root.get_node("SignalBus")
	var player: Node2D = main_node.get_node("Player") as Node2D
	var weapon_mount: Node2D = player.get_node("WeaponMount") as Node2D
	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var enemy_container: Node = main_node.get_node("EnemiesContainer")
	var proj_container: Node = main_node.get_node("ProjectilesContainer")

	var brute_data: Resource = load("res://resources/enemies/enemy_brute.tres")
	var tracer_data: Resource = load("res://resources/enemies/enemy_tracer.tres")
	var worm_data: Resource = load("res://resources/enemies/enemy_worm.tres")
	var bullet_packed: PackedScene = load("res://scenes/enemies/EnemyBullet.tscn") as PackedScene

	# 1. CRITICAL ORIGIN BUG REGRESSION TEST: player sits still at (0, 0)
	player.global_position = Vector2.ZERO
	_assert(is_equal_approx(float(player.get("hp")), 100.0), "Player starts at 100 HP")

	var enemy_types: Array = [brute_data, tracer_data, worm_data]
	var spawned_tracers: Array[Node2D] = []
	for i in range(10):
		var ang: float = TAU * float(i) / 10.0
		var pos: Vector2 = Vector2.from_angle(ang) * 440.0
		var d: Resource = enemy_types[i % 3]
		spawner.call(&"_spawn_enemy_immediate", pos, d, false)
		if d == tracer_data:
			spawned_tracers.append(enemy_container.get_child(enemy_container.get_child_count() - 1) as Node2D)

	for tr in spawned_tracers:
		if is_instance_valid(tr):
			var away_dir: Vector2 = tr.global_position.normalized()
			tr.call(&"_fire_bullet", away_dir)
			tr.call(&"_fire_bullet", away_dir)

	for f in range(20):
		await physics_frame
	_assert(is_equal_approx(float(player.get("hp")), 100.0), "Idle player at (0,0) took ZERO damage from 10 spawns & tracer bullets (hp=%.1f)" % float(player.get("hp")))

	for n in get_nodes_in_group(&"enemies"):
		if is_instance_valid(n):
			n.free()
	for b in get_nodes_in_group(&"enemy_bullets"):
		if is_instance_valid(b):
			b.free()
	await process_frame

	# 2. Extreme Red & Red T1 convergence checks
	signal_bus.fragment_absorbed.emit(1, 15) # red_t1
	await process_frame
	var red_t1_w: Node2D = weapon_mount.get_child(0) as Node2D
	_assert(int(red_t1_w.get("kills_per_heal")) == 15, "RedSlashWeapon kills_per_heal == 15")

	signal_bus.fragment_absorbed.emit(1, 30) # red_t2
	await process_frame
	var ext_red_w: Node2D = weapon_mount.get_child(0) as Node2D
	_assert(is_equal_approx(float(ext_red_w.get("fire_rate")), 1.52), "ExtremeRedWeapon fire_rate == 1.52 (~15%% slower)")
	_assert(int(ext_red_w.get("kills_per_heal")) == 15, "ExtremeRedWeapon kills_per_heal == 15")
	_assert(not bool(player.get("aegis_ready")), "Extreme Red aegis shield removed (initially false)")
	player.call(&"_process", 7.0)
	_assert(not bool(player.get("aegis_ready")), "Extreme Red aegis shield stays false after 7s")

	# 3. Converged Three-Color Overload Protocol checks
	_assert(int(game_state.get("OVERLOAD_SINGULARITY_THRESHOLD")) == 35, "Singularity threshold == 35")
	_assert(is_equal_approx(float(player.get("MAX_OVERLOAD_SHIELD")), 20.0), "MAX_OVERLOAD_SHIELD == 20.0")
	_assert(is_equal_approx(float(player.get("SINGULARITY_BLAST_RADIUS")), 280.0), "SINGULARITY_BLAST_RADIUS == 280.0")

	player.set("hp", float(player.get("max_hp")) - 20.0)
	player.set("overload_shield", 0.0)
	var hp_injured: float = float(player.get("hp"))
	signal_bus.fragment_absorbed.emit(1, 1)
	_assert(is_equal_approx(float(player.get("hp")), hp_injured), "Red overflow no longer directly heals HP")
	_assert(is_equal_approx(float(player.get("overload_shield")), 2.0), "Red overflow grants +2 temporary shield")
	for i in range(15):
		signal_bus.fragment_absorbed.emit(1, 1)
	_assert(is_equal_approx(float(player.get("overload_shield")), 20.0), "Temporary shield capped at 20")

	player.call(&"_process", 3.5)
	_assert(is_equal_approx(float(player.get("overload_shield")), 20.0), "Shield does not decay before 4s")
	player.call(&"_process", 0.5) # crosses 4.0s -> 19.0
	player.call(&"_process", 1.0) # 1.0s more -> 17.0
	var s_after: float = float(player.get("overload_shield"))
	_assert(s_after < 17.5 and s_after > 16.5, "Shield decays at 2/s after 4s delay (got=%.2f)" % s_after)

	player.set("_detonate_cd_timer", 0.6)
	signal_bus.fragment_absorbed.emit(2, 1)
	_assert(is_equal_approx(float(player.get("_detonate_cd_timer")), 0.35), "Blue overflow reduces detonate CD by 0.25s")
	_assert(is_equal_approx(float(player.call(&"get_overflow_as_mult")), 1.15), "Blue overflow grants +15%% AS")

	var before_m: int = 0
	for ch in proj_container.get_children():
		if ch.get_script() != null and String(ch.get_script().resource_path).ends_with("OverloadVirusMissile.gd"):
			before_m += 1
	signal_bus.fragment_absorbed.emit(3, 1)
	var new_missiles: Array[Node2D] = []
	for ch in proj_container.get_children():
		if ch.get_script() != null and String(ch.get_script().resource_path).ends_with("OverloadVirusMissile.gd"):
			new_missiles.append(ch as Node2D)
	_assert(new_missiles.size() - before_m == 1, "Purple overflow fires exactly 1 missile")
	if not new_missiles.is_empty():
		var m_dmg: float = float(new_missiles[new_missiles.size() - 1].get("damage"))
		_assert(is_equal_approx(m_dmg, 22.0), "Purple overflow missile damage == 22.0 (got=%.1f)" % m_dmg)

	# 4. Singularity burst finite radius (280px) & non-stacking 6s overclock (+20%% dmg, +15%% AS)
	var b_near: Node2D = bullet_packed.instantiate() as Node2D
	b_near.position = Vector2(200.0, 0.0)
	proj_container.add_child(b_near)
	var b_far: Node2D = bullet_packed.instantiate() as Node2D
	b_far.position = Vector2(420.0, 0.0)
	proj_container.add_child(b_far)

	var e_near: Node2D = (load("res://scenes/enemies/BaseEnemy.tscn") as PackedScene).instantiate() as Node2D
	e_near.position = Vector2(-200.0, 0.0)
	enemy_container.add_child(e_near)
	e_near.call(&"setup", brute_data, true)
	var e_far: Node2D = (load("res://scenes/enemies/BaseEnemy.tscn") as PackedScene).instantiate() as Node2D
	e_far.position = Vector2(-420.0, 0.0)
	enemy_container.add_child(e_far)
	e_far.call(&"setup", brute_data, true)

	var e_near_hp0: float = float(e_near.get("hp"))
	var e_far_hp0: float = float(e_far.get("hp"))

	signal_bus.singularity_overload_triggered.emit(6.0)
	signal_bus.singularity_overload_triggered.emit(6.0)
	var dmg_mult_after: float = float(player.call(&"get_total_damage_multiplier"))
	_assert(is_equal_approx(dmg_mult_after, 1.2), "Double singularity burst does NOT stack beyond +20%% dmg (got=%.2f)" % dmg_mult_after)
	await process_frame
	_assert(not is_instance_valid(b_near), "Singularity burst cleared enemy bullet inside 280px")
	_assert(is_instance_valid(b_far), "Singularity burst left enemy bullet outside 280px (420px) untouched")
	var e_near_dead_or_hurt: bool = (not is_instance_valid(e_near)) or (float(e_near.get("hp")) < e_near_hp0)
	_assert(e_near_dead_or_hurt, "Singularity burst damaged/killed enemy inside 280px")
	_assert(is_instance_valid(e_far) and is_equal_approx(float(e_far.get("hp")), e_far_hp0), "Singularity burst left enemy outside 280px (420px) untouched")

	var patches: Array = game_state.call(&"roll_patch_choices", 10)
	for p in patches:
		if p.patch_id == &"P04":
			game_state.call(&"install_patch", p)
			break
	_assert(int(game_state.call(&"get_overload_threshold")) == 28, "P04 reduces singularity threshold 35 -> 28")

	print("=== BUGFIX & M2.5 CONVERGENCE SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
