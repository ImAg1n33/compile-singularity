extends SceneTree

var _failures: Array[String] = []
var _checks: int = 0
var _singularity_count: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run_all_tests")


func _find_patch(gs: Node, pid: StringName) -> Resource:
	var list: Array = gs.call(&"roll_patch_choices", 20)
	for p in list:
		if p.patch_id == pid:
			return p
	return null


func _run_all_tests() -> void:
	print("=== P1 VERIFICATION START (04 P04 / 05 HP UNIFY / 06 FREEZE / 07 BOSS ENTRY) ===")

	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")
	bus.singularity_overload_triggered.connect(func(_d: float) -> void: _singularity_count += 1)

	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var player: Node2D = main_node.get_node("Player") as Node2D
	var weapon_mount: Node2D = player.get_node("WeaponMount") as Node2D
	var hud: CanvasLayer = main_node.get_node("BattleHUD") as CanvasLayer
	spawner.call(&"stop_wave")

	var p04: Resource = _find_patch(gs, &"P04")
	var p06: Resource = _find_patch(gs, &"P06")

	# =========================================================
	# 04: P04 Fast Compile immediate resolution
	# =========================================================
	print("--- [04] P04 Fast Compile ---")
	# 04a: Blue 13/15 -> P04 -> immediate blue_t1, next threshold 24
	gs.call(&"reset_run")
	gs.set("is_intermission", true)
	bus.fragment_absorbed.emit(2, 13) # note: ignored during intermission, test normal pickup before intermission
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(2, 13)
	gs.set("is_intermission", true)
	var prev_04a: Dictionary = gs.call(&"preview_p04_effect")
	_assert(String(prev_04a.get("text", "")).contains("幽蓝"), "04: P04 preview shows blue_t1 (%s)" % String(prev_04a.get("text", "")))
	gs.call(&"install_patch", p04)
	await process_frame
	_assert(int(gs.get("current_tier")) == 1 and gs.get("current_form").form_id == &"blue_t1", "04: 13/15 blue + P04 immediately compiles blue_t1")
	_assert(int(gs.call(&"get_current_threshold")) == 24, "04: Next threshold after T1 P04 is 24 (got=%d)" % int(gs.call(&"get_current_threshold")))

	# 04b: T1 blue + 25/30 purple -> P04 -> immediate blue_purple_t2
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(3, 25)
	gs.set("is_intermission", true)
	gs.call(&"install_patch", p04)
	await process_frame
	_assert(int(gs.get("current_tier")) == 2 and gs.get("current_form").form_id == &"blue_purple_t2", "04: T1 blue + 25/30 purple + P04 immediately compiles blue_purple_t2")

	# 04c: Multi-color qualified picks highest
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(1, 13)
	bus.fragment_absorbed.emit(2, 14)
	gs.set("is_intermission", true)
	gs.call(&"install_patch", p04)
	await process_frame
	_assert(gs.get("current_form").form_id == &"blue_t1", "04: Multi-color qualified picks highest (blue 14 > red 13)")

	# 04d: Tie picks earliest reached color, preview matches result
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(1, 12) # red reaches 12 first
	bus.fragment_absorbed.emit(2, 12) # blue reaches 12 second
	gs.set("is_intermission", true)
	var prev_tie: Dictionary = gs.call(&"preview_p04_effect")
	gs.call(&"install_patch", p04)
	await process_frame
	_assert(gs.get("current_form").form_id == &"red_t1", "04: Tie picks earliest reached color (red_t1)")
	_assert(String(prev_tie.get("text", "")).contains("赤红"), "04: Tie preview matches final compiled form (%s)" % String(prev_tie.get("text", "")))
	_assert(weapon_mount.get_child_count() == 1, "04: Weapon mount has exactly 1 weapon after compile")

	# 04e: Under threshold preserves progress
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(2, 10)
	gs.set("is_intermission", true)
	gs.call(&"install_patch", p04)
	await process_frame
	_assert(int(gs.get("current_tier")) == 0 and int(gs.call(&"get_energy", 2)) == 10 and int(gs.call(&"get_current_threshold")) == 12, "04: Under threshold keeps 10/12 progress")

	# 04f: Max tier 23/35 preview + 30/35 deferred singularity burst
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(2, 15)
	bus.fragment_absorbed.emit(2, 30)
	bus.fragment_absorbed.emit(1, 23) # overload_progress = 23/35
	gs.set("is_intermission", true)
	var prev_ov1: Dictionary = gs.call(&"preview_p04_effect")
	_assert(String(prev_ov1.get("text", "")).contains("35") and String(prev_ov1.get("text", "")).contains("28") and String(prev_ov1.get("text", "")).contains("5"), "04: Max-tier 23/35 preview shows 35->28 and 5 remaining (%s)" % String(prev_ov1.get("text", "")))
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(1, 7) # now 30/35
	gs.set("is_intermission", true)
	_singularity_count = 0
	gs.call(&"install_patch", p04) # 30 >= 28 -> remainder 2, deferred!
	_assert(int(gs.get("overload_progress")) == 2, "04: 30/35 + P04 keeps remainder 2 (got=%d)" % int(gs.get("overload_progress")))
	_assert(_singularity_count == 0, "04: Deferred singularity does NOT fire during intermission")
	_assert(bool(gs.get("pending_singularity_burst")), "04: pending_singularity_burst is set")
	gs.set("is_intermission", false)
	gs.call(&"flush_pending_combat_triggers")
	gs.call(&"flush_pending_combat_triggers") # calling twice must still emit only once
	_assert(_singularity_count == 1, "04: Deferred singularity fires ONCE on resume (got=%d)" % _singularity_count)
	Engine.time_scale = 1.0

	# =========================================================
	# 05: Unified Max HP regardless of fusion order
	# =========================================================
	print("--- [05] Unified Max HP ---")
	var pairs: Array[Array] = [
		[1, 2, 110.0, &"red_blue_t2"],
		[2, 1, 110.0, &"red_blue_t2"],
		[1, 3, 120.0, &"red_purple_t2"],
		[3, 1, 120.0, &"red_purple_t2"],
		[2, 3, 100.0, &"blue_purple_t2"],
		[3, 2, 100.0, &"blue_purple_t2"],
		[1, 1, 140.0, &"red_t2"],
	]
	for pair in pairs:
		gs.call(&"reset_run")
		player.set("hp", 100.0)
		player.call(&"apply_form", gs.get("current_form"), false)
		bus.fragment_absorbed.emit(int(pair[0]), 15)
		await process_frame
		bus.fragment_absorbed.emit(int(pair[1]), 30)
		await process_frame
		var expected_hp: float = float(pair[2])
		var got_hp: float = float(player.get("max_hp"))
		_assert(is_equal_approx(got_hp, expected_hp), "05: Order (%d->%d) %s max_hp == %.0f (got=%.1f)" % [pair[0], pair[1], String(pair[3]), expected_hp, got_hp])
		Engine.time_scale = 1.0

	# P06 at 3 timings each adds exactly +25
	for stage in range(3):
		gs.call(&"reset_run")
		player.set("hp", 100.0)
		player.call(&"apply_form", gs.get("current_form"), false)
		if stage == 0:
			gs.call(&"install_patch", p06)
		bus.fragment_absorbed.emit(1, 15)
		await process_frame
		if stage == 1:
			gs.call(&"install_patch", p06)
		bus.fragment_absorbed.emit(2, 30)
		await process_frame
		if stage == 2:
			gs.call(&"install_patch", p06)
		await process_frame
		_assert(is_equal_approx(float(player.get("max_hp")), 135.0), "05: P06 at stage %d with red_blue yields 110+25=135 (got=%.1f)" % [stage, float(player.get("max_hp"))])
		Engine.time_scale = 1.0

	# Lowering max HP clamps without extra damage
	player.set("hp", 50.0)
	player.call(&"apply_form", gs.get("current_form"), false)
	_assert(is_equal_approx(float(player.get("hp")), 50.0), "05: Re-applying same form does NOT heal injured player")
	gs.call(&"reset_run")
	player.set("hp", 135.0)
	player.call(&"apply_form", gs.get("current_form"), false)
	_assert(is_equal_approx(float(player.get("max_hp")), 100.0) and is_equal_approx(float(player.get("hp")), 100.0), "05: Dropping max_hp clamps hp 135 -> 100 without extra damage")

	# Full scene reload reset restores 100/100
	player.set("hp", 100.0)
	gs.call(&"reset_run")
	player.call(&"apply_form", gs.get("current_form"), false)
	_assert(is_equal_approx(float(player.get("max_hp")), 100.0) and is_equal_approx(float(player.get("hp")), 100.0), "05: Reset restores 100/100")

	# =========================================================
	# 06: Freeze combat buffs during intermission
	# =========================================================
	print("--- [06] Intermission Buff Freeze ---")
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(2, 15)
	bus.fragment_absorbed.emit(2, 30)
	player.set("_blue_haste_buff_timer", 3.0)
	player.set("_singularity_overclock_timer", 6.0)
	player.set("_shield_no_gain_timer", 1.0)
	player.set("overload_shield", 10.0)

	gs.set("is_intermission", true)
	player.call(&"_process", 10.0)
	hud.call(&"_process", 10.0)
	_assert(is_equal_approx(float(player.call(&"get_blue_haste_remaining")), 3.0), "06: Blue haste frozen during 10s intermission")
	_assert(is_equal_approx(float(player.call(&"get_singularity_overclock_remaining")), 6.0), "06: Singularity overclock frozen during 10s intermission")
	_assert(is_equal_approx(float(player.get("overload_shield")), 10.0), "06: Shield decay frozen during 10s intermission")

	gs.set("is_intermission", false)
	player.call(&"_process", 3.1)
	_assert(float(player.call(&"get_blue_haste_remaining")) <= 0.01, "06: Blue haste expires after resuming ~3.1s")
	_assert(is_equal_approx(float(player.call(&"get_singularity_overclock_remaining")), 2.9), "06: Singularity overclock ticks down to 2.9s after resuming 3.1s")
	Engine.time_scale = 1.0

	# =========================================================
	# 07: Boss safe entry distance
	# =========================================================
	print("--- [07] Boss Safe Entry Distance ---")
	var test_positions: Array[Dictionary] = [
		{"pos": Vector2(0.0, -290.0), "expect_moved": true},
		{"pos": Vector2(0.0, -240.0), "expect_moved": true},
		{"pos": Vector2(0.0, 0.0), "expect_moved": false},
		{"pos": Vector2(-800.0, -500.0), "expect_moved": false},
		{"pos": Vector2(800.0, -500.0), "expect_moved": false},
		{"pos": Vector2(800.0, 500.0), "expect_moved": false},
		{"pos": Vector2(-800.0, 500.0), "expect_moved": false},
	]
	for tp in test_positions:
		for n in get_nodes_in_group(&"enemies"):
			if is_instance_valid(n):
				n.free()
		gs.call(&"reset_run")
		player.set("hp", 100.0)
		player.call(&"apply_form", gs.get("current_form"), false)
		player.set("_invuln_timer", 0.0)
		var start_p: Vector2 = tp["pos"]
		player.global_position = start_p
		gs.set("current_wave", 5)
		var boss_port: Resource = gs.call(&"make_boss_port")
		bus.intermission_completed.emit(boss_port)
		await process_frame
		await physics_frame
		await physics_frame
		var bosses: Array[Node] = get_nodes_in_group(&"boss")
		_assert(bosses.size() == 1, "07: Exactly 1 Boss spawned from %s" % str(start_p))
		if not bosses.is_empty():
			var b: Node2D = bosses[0] as Node2D
			var dist: float = player.global_position.distance_to(b.global_position)
			_assert(dist >= 280.0, "07: Safe distance >= 280 from %s (got=%.1f)" % [str(start_p), dist])
			if not bool(tp["expect_moved"]):
				_assert(player.global_position.distance_to(start_p) < 1.0, "07: Safe position %s was NOT moved" % str(start_p))
			_assert(is_equal_approx(float(player.get("hp")), 100.0), "07: Full HP intact entering Boss from %s" % str(start_p))

	print("=== P1 VERIFICATION SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
