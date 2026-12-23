extends SceneTree

var _failures: Array[String] = []
var _checks: int = 0
var _damage_log: Array[Dictionary] = []
var _infected_log: Array[Dictionary] = []
var _exploded_log: Array[Dictionary] = []
var _victory_count: int = 0
var _kill_count: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run_all_tests")


func _clear_arena(main_node: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in main_node.get_node("ProjectilesContainer").get_children():
		c.free()
	for c in main_node.get_node("VFXContainer").get_children():
		c.free()
	var gs: Node = root.get_node("GameState")
	if gs.get("pending_friendly_minions") != null:
		gs.set("pending_friendly_minions", 0)
	if gs.get("spawn_epoch") != null:
		gs.set("spawn_epoch", int(gs.get("spawn_epoch")) + 1)


func _run_all_tests() -> void:
	print("=== P0 VERIFICATION START (01 HAMMER / 02 CONTAGION / 03 BOSS VIRUS) ===")

	var game_state: Node = root.get_node("GameState")
	var signal_bus: Node = root.get_node("SignalBus")

	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	spawner.call(&"stop_wave")
	_clear_arena(main_node)

	if signal_bus.has_signal(&"damage_dealt"):
		signal_bus.connect(&"damage_dealt", func(t: Node2D, amt: float, src: StringName) -> void:
			_damage_log.append({"target_id": t.get_instance_id() if is_instance_valid(t) else 0, "amount": amt, "source": src})
		)
	if signal_bus.has_signal(&"virus_infected"):
		signal_bus.connect(&"virus_infected", func(t: Node2D, src: Node2D, from_spread: bool) -> void:
			_infected_log.append({"target_id": t.get_instance_id() if is_instance_valid(t) else 0, "src_id": src.get_instance_id() if is_instance_valid(src) else 0, "from_spread": from_spread})
		)
	if signal_bus.has_signal(&"virus_exploded"):
		signal_bus.connect(&"virus_exploded", func(t: Node2D, _pos: Vector2, dmg: float) -> void:
			_exploded_log.append({"target_id": t.get_instance_id() if is_instance_valid(t) else 0, "damage": dmg})
		)
	signal_bus.game_victory.connect(func() -> void: _victory_count += 1)
	signal_bus.enemy_killed.connect(func(_e: Node2D, _c: int, _s: StringName) -> void: _kill_count += 1)

	var player: Node2D = main_node.get_node("Player") as Node2D
	var weapon_mount: Node2D = player.get_node("WeaponMount") as Node2D
	var enemy_container: Node = main_node.get_node("EnemiesContainer")
	var boss_packed: PackedScene = load("res://scenes/enemies/Boss.tscn") as PackedScene
	var enemy_packed: PackedScene = load("res://scenes/enemies/BaseEnemy.tscn") as PackedScene
	var brute_data: Resource = load("res://resources/enemies/enemy_brute.tres")

	# =========================================================
	# 01: Red+Purple Blast Hammer vs Boss
	# =========================================================
	print("--- [01] BlastHammer vs Boss ---")
	game_state.call(&"reset_run")
	_clear_arena(main_node)
	game_state.set("current_wave", 6)
	var rp_form: Resource = load("res://resources/forms/form_red_purple_t2.tres")
	var orig_rp_crit: float = float(rp_form.get("crit_chance_bonus"))
	rp_form.set("crit_chance_bonus", 0.0) # control non-crit
	game_state.set("current_tier", 2)
	game_state.set("current_form", rp_form)
	player.call(&"apply_form", rp_form, false)
	var weapon: Node2D = weapon_mount.get_child(weapon_mount.get_child_count() - 1) as Node2D
	weapon.set_process(false) # disable auto-fire BEFORE spawning Boss
	player.global_position = Vector2(0.0, -140.0) # 150px below Boss at (0, -290)

	var boss: Node2D = boss_packed.instantiate() as Node2D
	boss.position = Vector2(0.0, -290.0)
	enemy_container.add_child(boss)
	await process_frame

	_damage_log.clear()
	weapon.call(&"_perform_hammer_slam", Vector2.UP)
	var hp_after_1: float = float(boss.get("hp"))
	var expected_hp_1: float = float(boss.get("max_hp")) - (36.0 * 1.3 + 48.0 * 0.55)
	_assert(absf(hp_after_1 - expected_hp_1) <= 0.1, "01: Single non-crit BlastHammer swing on full Boss deals 73.2 (46.8 + 26.4), got hp=%.2f (expected %.2f)" % [hp_after_1, expected_hp_1])

	# 20 consecutive effective solo swings
	var prev_hp: float = hp_after_1
	var all_decreased: bool = true
	for i in range(20):
		weapon.call(&"_perform_hammer_slam", Vector2.UP)
		var cur_hp: float = float(boss.get("hp"))
		if not (cur_hp < prev_hp - 1.0):
			all_decreased = false
		prev_hp = cur_hp
	_assert(all_decreased, "01: 20 consecutive solo BlastHammer swings each damaged Boss (final hp=%.2f)" % prev_hp)

	# Same swing hits both regular enemy and Boss
	boss.set("hp", float(boss.get("max_hp")))
	boss.set("phase", 1)
	var e_side: Node2D = enemy_packed.instantiate() as Node2D
	e_side.position = Vector2(45.0, -260.0)
	enemy_container.add_child(e_side)
	e_side.call(&"setup", brute_data, true)
	var hp_boss_before_dual: float = float(boss.get("hp"))
	var hp_mob_before_dual: float = float(e_side.get("hp"))
	weapon.call(&"_perform_hammer_slam", Vector2.UP)
	_assert(float(boss.get("hp")) < hp_boss_before_dual - 70.0, "01: Dual-target swing hits Boss")
	_assert(is_instance_valid(e_side) and float(e_side.get("hp")) < hp_mob_before_dual - 40.0, "01: Dual-target swing hits elite mob")

	# Regular enemy bowling-launched into Boss (depth 0 -> 1)
	var hp_boss_before_bowl: float = float(boss.get("hp"))
	_damage_log.clear()
	e_side.global_position = boss.global_position + Vector2(0.0, 58.0)
	e_side.call(&"apply_bowling_launch", Vector2.UP * 500.0, 48.0, 140.0, 0)
	e_side.call(&"_trigger_bowling_explosion")
	var boss_bowl_hits: int = 0
	for entry in _damage_log:
		if int(entry["target_id"]) == boss.get_instance_id():
			boss_bowl_hits += 1
	_assert(float(boss.get("hp")) < hp_boss_before_bowl - 40.0, "01: Bowling mob explosion damages Boss (%.1f -> %.1f)" % [hp_boss_before_bowl, float(boss.get("hp"))])
	if not _damage_log.is_empty():
		_assert(boss_bowl_hits == 1, "01: Bowling mob explosion hits Boss exactly once (no double depth>0 charge, got=%d)" % boss_bowl_hits)

	# Lethal hit stops immediately without double death/victory
	var lethal_boss_id: int = boss.get_instance_id()
	boss.set("hp", 20.0)
	_victory_count = 0
	_kill_count = 0
	_damage_log.clear()
	game_state.set("is_victory", false)
	weapon.call(&"_perform_hammer_slam", Vector2.UP)
	var lethal_timer: SceneTreeTimer = create_timer(0.8, true, false, true)
	await lethal_timer.timeout
	await process_frame
	_assert(_victory_count == 1, "01: Lethal BlastHammer hit emits victory exactly once (got=%d)" % _victory_count)
	if not _damage_log.is_empty():
		var boss_lethal_hits: int = 0
		for entry in _damage_log:
			if int(entry["target_id"]) == lethal_boss_id:
				boss_lethal_hits += 1
		_assert(boss_lethal_hits == 1, "01: Lethal direct slam stops after first fatal hit (got=%d)" % boss_lethal_hits)
	rp_form.set("crit_chance_bonus", orig_rp_crit)
	Engine.time_scale = 1.0

	# =========================================================
	# 02: Extreme Purple Contagion
	# =========================================================
	print("--- [02] Extreme Purple Contagion ---")
	game_state.call(&"reset_run")
	_clear_arena(main_node)
	var ep_form: Resource = load("res://resources/forms/form_purple_t2.tres")
	game_state.set("current_tier", 2)
	game_state.set("current_form", ep_form)
	player.call(&"apply_form", ep_form, false)
	weapon_mount.get_child(weapon_mount.get_child_count() - 1).set_process(false)
	player.global_position = Vector2(-500.0, 400.0) # far away

	var r1: Node2D = enemy_packed.instantiate() as Node2D
	r1.position = Vector2(0.0, 0.0)
	enemy_container.add_child(r1)
	r1.call(&"setup", brute_data, false)
	var r2: Node2D = enemy_packed.instantiate() as Node2D
	r2.position = Vector2(58.0, 0.0)
	enemy_container.add_child(r2)
	r2.call(&"setup", brute_data, false)
	await process_frame

	_exploded_log.clear()
	r1.call(&"apply_virus", 34.0, 85.0, true, true)
	r1.call(&"take_damage", 999.0, Vector2.ZERO, &"test_kill")
	await process_frame
	_assert(is_instance_valid(r2) and absf(float(r2.get("hp")) - 1.0) <= 0.1, "02: Second brute dropped to 1 HP by contagious virus (got=%.2f)" % (float(r2.get("hp")) if is_instance_valid(r2) else -1.0))
	var r2_infected: bool = is_instance_valid(r2) and bool(r2.get("_has_virus"))
	_assert(r2_infected, "02: Surviving second brute IS infected (_has_virus=true, immune=%.2f)" % (float(r2.get("_virus_immune_timer")) if is_instance_valid(r2) else -1.0))

	# Wait for r2 virus timer to pop once
	if is_instance_valid(r2):
		var r2_id: int = r2.get_instance_id()
		for f in range(110):
			if not is_instance_valid(r2):
				break
			r2.call(&"_physics_process", 0.02)
		var r2_pops: int = 0
		for ex in _exploded_log:
			if int(ex["target_id"]) == r2_id:
				r2_pops += 1
		if not _exploded_log.is_empty():
			_assert(r2_pops == 1, "02: Infected survivor virus pops exactly once on expiry (got=%d)" % r2_pops)
		else:
			_assert(not is_instance_valid(r2) or bool(r2.get("_virus_triggered")), "02: Infected survivor virus triggered on expiry")

	# Early-death case on surviving second brute
	_clear_arena(main_node)
	var ra: Node2D = enemy_packed.instantiate() as Node2D
	ra.position = Vector2(0.0, 0.0)
	enemy_container.add_child(ra)
	ra.call(&"setup", brute_data, false)
	var rb: Node2D = enemy_packed.instantiate() as Node2D
	rb.position = Vector2(58.0, 0.0)
	enemy_container.add_child(rb)
	rb.call(&"setup", brute_data, false)
	_exploded_log.clear()
	ra.call(&"apply_virus", 34.0, 85.0, true, true)
	ra.call(&"take_damage", 999.0, Vector2.ZERO, &"test_kill")
	var rb_id: int = rb.get_instance_id()
	rb.call(&"take_damage", 999.0, Vector2.ZERO, &"test_kill")
	if not _exploded_log.is_empty():
		var rb_pops: int = 0
		for ex in _exploded_log:
			if int(ex["target_id"]) == rb_id:
				rb_pops += 1
		_assert(rb_pops == 1, "02: Early death on infected survivor explodes exactly once (got=%d)" % rb_pops)

	# A -> B -> C chain (A cannot reach C directly; radius 85 * 1.35 = 114.75px)
	_clear_arena(main_node)
	_infected_log.clear()
	var ea: Node2D = enemy_packed.instantiate() as Node2D
	ea.position = Vector2(0.0, 0.0)
	enemy_container.add_child(ea)
	ea.call(&"setup", brute_data, true)
	var eb: Node2D = enemy_packed.instantiate() as Node2D
	eb.position = Vector2(100.0, 0.0)
	enemy_container.add_child(eb)
	eb.call(&"setup", brute_data, true)
	var ec: Node2D = enemy_packed.instantiate() as Node2D
	ec.position = Vector2(200.0, 0.0)
	enemy_container.add_child(ec)
	ec.call(&"setup", brute_data, true)

	ea.call(&"apply_virus", 34.0, 85.0, true, true)
	ea.call(&"_trigger_virus_explosion")
	_assert(bool(eb.get("_has_virus")), "02: Extreme Purple chain infects B from A")
	_assert(not bool(ec.get("_has_virus")), "02: A does NOT directly reach C")
	eb.call(&"_trigger_virus_explosion")
	_assert(bool(ec.get("_has_virus")), "02: Extreme Purple chain propagates A -> B -> C")
	ec.call(&"_trigger_virus_explosion")
	_assert(not bool(ea.get("_has_virus")), "02: Chain does not loop back to already-expired A")

	# Tier 1 purple does NOT spread
	_clear_arena(main_node)
	var p1_form: Resource = load("res://resources/forms/form_purple_t1.tres")
	game_state.set("current_tier", 1)
	game_state.set("current_form", p1_form)
	player.call(&"apply_form", p1_form, false)
	weapon_mount.get_child(weapon_mount.get_child_count() - 1).set_process(false)
	var t1a: Node2D = enemy_packed.instantiate() as Node2D
	t1a.position = Vector2(0.0, 0.0)
	enemy_container.add_child(t1a)
	t1a.call(&"setup", brute_data, true)
	var t1b: Node2D = enemy_packed.instantiate() as Node2D
	t1b.position = Vector2(70.0, 0.0)
	enemy_container.add_child(t1b)
	t1b.call(&"setup", brute_data, true)
	var t1b_hp0: float = float(t1b.get("hp"))
	t1a.call(&"apply_virus", 26.0, 85.0, false, false)
	t1a.call(&"_trigger_virus_explosion")
	_assert(float(t1b.get("hp")) < t1b_hp0 - 20.0, "02: Tier 1 Purple virus deals AoE damage to B")
	_assert(not bool(t1b.get("_has_virus")), "02: Tier 1 Purple virus does NOT infect B")

	# Dense crowd minion cap check (<= 12 including pending)
	_clear_arena(main_node)
	game_state.set("current_tier", 2)
	game_state.set("current_form", ep_form)
	player.call(&"apply_form", ep_form, false)
	weapon_mount.get_child(weapon_mount.get_child_count() - 1).set_process(false)
	var crowd: Array[Node2D] = []
	for i in range(20):
		var ce: Node2D = enemy_packed.instantiate() as Node2D
		ce.position = Vector2(float(i % 5) * 28.0, float(i / 5) * 28.0)
		enemy_container.add_child(ce)
		ce.call(&"setup", brute_data, false)
		ce.call(&"apply_virus", 34.0, 85.0, true, true)
		crowd.append(ce)
	for ce in crowd:
		if is_instance_valid(ce) and not bool(ce.get("is_dead")):
			ce.call(&"take_damage", 999.0, Vector2.ZERO, &"test_crowd")
	await process_frame
	await process_frame
	var total_minions: int = get_nodes_in_group(&"friendly_minions").size()
	_assert(total_minions <= 12, "02: Dense crowd burst respects friendly minion cap <= 12 (got=%d)" % total_minions)

	# =========================================================
	# 03: Purple Projectiles Virus Mark on Boss
	# =========================================================
	print("--- [03] Purple Projectiles vs Boss ---")
	var proj_packed: PackedScene = load("res://scenes/player/weapons/PlayerProjectile.tscn") as PackedScene
	var proj_container: Node = main_node.get_node("ProjectilesContainer")

	# 03a: Tier 1 Purple single real projectile (14 direct + 26 virus)
	game_state.call(&"reset_run")
	_clear_arena(main_node)
	game_state.set("current_wave", 6)
	game_state.set("current_tier", 1)
	game_state.set("current_form", p1_form)
	player.call(&"apply_form", p1_form, false)
	weapon_mount.get_child(weapon_mount.get_child_count() - 1).set_process(false)
	player.global_position = Vector2(0.0, 0.0)

	var boss_p1: Node2D = boss_packed.instantiate() as Node2D
	boss_p1.position = Vector2(0.0, -290.0)
	enemy_container.add_child(boss_p1)
	boss_p1.set_physics_process(true)
	await process_frame

	var p1_bolt: Node2D = proj_packed.instantiate() as Node2D
	p1_bolt.position = boss_p1.global_position + Vector2(0.0, 20.0)
	proj_container.add_child(p1_bolt)
	p1_bolt.call(&"setup", Vector2.UP, 920.0, 14.0, Color("#B833FF"), boss_p1)
	p1_bolt.call(&"set_virus_payload", 26.0, 85.0, false, false, &"purple_virus")
	await physics_frame
	await process_frame
	var hp_p1_direct: float = float(boss_p1.get("hp"))
	var expected_p1_hp: float = float(boss_p1.get("max_hp")) - 14.0
	_assert(absf(hp_p1_direct - expected_p1_hp) <= 0.1, "03: T1 purple bolt direct hit deals 14.0 (got=%.2f, expected=%.2f)" % [hp_p1_direct, expected_p1_hp])
	_assert(bool(boss_p1.get("_virus_active")), "03: T1 purple bolt attaches Boss virus mark")
	# Advance 1.6s combat time via physics_process steps (with no further attacks)
	_exploded_log.clear()
	for s in range(85):
		if not is_instance_valid(boss_p1):
			break
		boss_p1.call(&"_physics_process", 0.02)
	var hp_p1_after: float = float(boss_p1.get("hp"))
	_assert(absf((hp_p1_direct - hp_p1_after) - 26.0) <= 0.1, "03: T1 purple Boss virus pops once for 26.0 (delta=%.2f)" % (hp_p1_direct - hp_p1_after))

	# 03b: Extreme Purple single real projectile (16 direct + 34 virus)
	var hp_p2_start: float = float(boss_p1.get("hp"))
	var p2_bolt: Node2D = proj_packed.instantiate() as Node2D
	p2_bolt.position = boss_p1.global_position + Vector2(0.0, 20.0)
	proj_container.add_child(p2_bolt)
	p2_bolt.call(&"setup", Vector2.UP, 940.0, 16.0, Color("#D655FF"), boss_p1)
	p2_bolt.call(&"set_virus_payload", 34.0, 85.0, true, true, &"extreme_purple")
	await physics_frame
	await process_frame
	var hp_p2_direct: float = float(boss_p1.get("hp"))
	_assert(absf((hp_p2_start - hp_p2_direct) - 16.0) <= 0.1, "03: Extreme purple bolt direct hit deals 16.0 (delta=%.2f)" % (hp_p2_start - hp_p2_direct))
	_assert(bool(boss_p1.get("_virus_active")), "03: Extreme purple bolt attaches Boss virus mark")
	for s in range(85):
		if not is_instance_valid(boss_p1):
			break
		boss_p1.call(&"_physics_process", 0.02)
	var hp_p2_after: float = float(boss_p1.get("hp"))
	_assert(absf((hp_p2_direct - hp_p2_after) - 34.0) <= 0.1, "03: Extreme purple Boss virus pops once for 34.0 (delta=%.2f)" % (hp_p2_direct - hp_p2_after))

	# 03c: Continuous firing 5.0s -> repeated hits do NOT infinitely reset virus timer
	_damage_log.clear()
	var sim_t: float = 0.0
	var fire_acc: float = 0.0
	while sim_t < 5.0 and is_instance_valid(boss_p1):
		if fire_acc <= 0.0:
			fire_acc = 0.285
			boss_p1.call(&"apply_virus_mark", 1.5, 34.0)
		boss_p1.call(&"_physics_process", 0.05)
		fire_acc -= 0.05
		sim_t += 0.05
	var cont_pops: int = 0
	for d in _damage_log:
		if StringName(d["source"]) == &"virus_pop":
			cont_pops += 1
	if not _damage_log.is_empty():
		_assert(cont_pops >= 3, "03: Continuous 5s fire triggers >=3 virus pops (got=%d)" % cont_pops)

	# 03d: Phase transition preserves active virus mark
	boss_p1.set("hp", float(boss_p1.get("max_hp")) * 0.71) # just above 70%
	boss_p1.set("phase", 1)
	boss_p1.set("_virus_active", false)
	boss_p1.call(&"apply_virus_mark", 1.5, 34.0)
	boss_p1.call(&"take_damage", 50.0, Vector2.ZERO, &"test_phase") # drops to 1510 -> P2
	_assert(int(boss_p1.get("phase")) == 2 and bool(boss_p1.get("_virus_active")), "03: Virus mark persists across Boss phase transition")

	# 03e: Blank projectile does NOT attach virus
	boss_p1.set("_virus_active", false)
	var b_bolt: Node2D = proj_packed.instantiate() as Node2D
	b_bolt.position = boss_p1.global_position + Vector2(0.0, 20.0)
	proj_container.add_child(b_bolt)
	b_bolt.call(&"setup", Vector2.UP, 900.0, 18.0, Color("#F0F6FF"), boss_p1)
	await physics_frame
	await process_frame
	_assert(not bool(boss_p1.get("_virus_active")), "03: Blank projectile does NOT attach virus mark")

	# 03f: Virus lethal kill clears mark & does not double pop
	boss_p1.set("hp", 20.0)
	boss_p1.call(&"apply_virus_mark", 1.5, 34.0)
	_exploded_log.clear()
	game_state.set("is_victory", false)
	for s in range(95):
		if not is_instance_valid(boss_p1):
			break
		boss_p1.call(&"_physics_process", 0.02)
	var lethal_wait: SceneTreeTimer = create_timer(0.8, true, false, true)
	await lethal_wait.timeout
	await process_frame
	_assert(bool(game_state.get("is_victory")), "03: Boss virus mark can score lethal kill")
	if not _exploded_log.is_empty():
		_assert(_exploded_log.size() == 1, "03: Lethal Boss virus mark pops once (got=%d)" % _exploded_log.size())

	print("=== P0 VERIFICATION SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
