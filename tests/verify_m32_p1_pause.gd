extends SceneTree

# M3.2.1 P0-01 Hardened Pause & Mid-Chain Interrupt Verification
# - Unpaused control run records exact hop sequence [1,2,3,4] and timestamps.
# - Consecutive multi-pause test (pause after hop 1, resume, pause after hop 2, resume).
# - All 5 interrupt cases (intermission, F1, death, Boss victory, pause->MainMenu) strictly assert 0 < _pop_count < 4 BEFORE transition.
# - Headless mode explicitly tags [HEADLESS_ACTION_INPUT]; windowed mode uses REAL KEY_SPACE & REAL MOUSE_BUTTON_RIGHT with ZERO fallback!

var _failures: Array[String] = []
var _checks: int = 0
var _pop_count: int = 0
var _pop_events: Array[Dictionary] = []
var _is_windowed: bool = false
var _control_seq: Array[int] = []


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _key(k: int) -> void:
	for pr in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pr
		root.push_input(ev)
		await process_frame


func _trigger_detonate_input(use_rmb: bool, label: String) -> bool:
	if _is_windowed:
		# Windowed mode: STRICT real event path with ZERO Input.action_press fallback!
		if use_rmb:
			var center: Vector2 = root.get_visible_rect().size * 0.5
			var ev_d: InputEventMouseButton = InputEventMouseButton.new()
			ev_d.button_index = MOUSE_BUTTON_RIGHT
			ev_d.button_mask = MOUSE_BUTTON_MASK_RIGHT
			ev_d.position = center
			ev_d.global_position = center
			ev_d.pressed = true
			Input.parse_input_event(ev_d)
			await process_frame
			var ev_u: InputEventMouseButton = InputEventMouseButton.new()
			ev_u.button_index = MOUSE_BUTTON_RIGHT
			ev_u.button_mask = 0
			ev_u.position = center
			ev_u.global_position = center
			ev_u.pressed = false
			Input.parse_input_event(ev_u)
			print("INPUT_PATH label=%s mode=WINDOWED_REAL_RMB fallback=false" % label)
		else:
			var ek_d: InputEventKey = InputEventKey.new()
			ek_d.keycode = KEY_SPACE
			ek_d.physical_keycode = KEY_SPACE
			ek_d.pressed = true
			Input.parse_input_event(ek_d)
			await process_frame
			var ek_u: InputEventKey = InputEventKey.new()
			ek_u.keycode = KEY_SPACE
			ek_u.physical_keycode = KEY_SPACE
			ek_u.pressed = false
			Input.parse_input_event(ek_u)
			print("INPUT_PATH label=%s mode=WINDOWED_REAL_SPACE fallback=false" % label)
	else:
		# Headless mode: explicitly labeled action-input test (does NOT pretend to test physical RMB driver path)
		Input.action_press("detonate")
		await process_frame
		Input.action_release("detonate")
		print("INPUT_PATH label=%s mode=HEADLESS_ACTION_INPUT requested_rmb=%s" % [label, str(use_rmb)])
	return true


func _clear_arena(m: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in m.get_node("ProjectilesContainer").get_children(): c.free()
	for c in m.get_node("VFXContainer").get_children(): c.free()


func _setup_chain_fixture(m: Node2D, with_p03: bool) -> Dictionary:
	var gs: Node = root.get_node("GameState")
	gs.call(&"reset_run")
	_clear_arena(m)
	var sp: Node2D = m.get_node("TestSpawner") as Node2D
	var p: Node2D = m.get_node("Player") as Node2D
	sp.call(&"stop_wave")
	p.global_position = Vector2.ZERO
	p.set("_invuln_timer", 0.0)
	p.set("_detonate_cd_timer", 0.0)
	p.set("_detonate_input_lock_timer", 0.0)
	p.set("_targeted_fragment", null)
	p.set("hp", 50.0)
	p.set("max_hp", 100.0)
	p.set("overload_shield", 0.0)
	var wm: Node2D = p.get_node("WeaponMount") as Node2D
	if wm.get_child_count() > 0:
		wm.get_child(0).set("_cooldown", 30.0)
		wm.get_child(0).set_process(false)
	if with_p03:
		for pt in gs.get("_patch_catalog"):
			if pt.patch_id == &"P03":
				gs.call(&"install_patch", pt)
				break
	var fpack: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var fc: Node = m.get_node("FragmentsContainer")
	for x in [120, 270, 420, 570]:
		var f: Node2D = fpack.instantiate() as Node2D
		f.position = Vector2(x, 0)
		fc.add_child(f)
		f.call(&"setup", 2, 1, Vector2.ZERO, false)
		if f.get("_active_tween") != null:
			(f.get("_active_tween") as Tween).kill()
		f.set("is_ejecting", false)
		f.set("is_pickup_locked", false)
		f.global_position = Vector2(x, 0)
	sp.call(&"_spawn_enemy_immediate", Vector2(580, 0), sp.ENEMY_BRUTE_DATA, false)
	var en: Node2D = m.get_node("EnemiesContainer").get_child(-1) as Node2D
	_pop_count = 0
	_pop_events.clear()
	return {"player": p, "spawner": sp, "enemy": en}


func _hop_seq() -> Array[int]:
	var seq: Array[int] = []
	for ev in _pop_events:
		seq.append(int(ev["idx"]))
	return seq


func _wait_for_hop(target_hops: int, max_frames: int = 60) -> void:
	var guard_f: int = 0
	while _pop_count < target_hops and guard_f < max_frames:
		await process_frame
		guard_f += 1


func _run_unpaused_control() -> void:
	var gs: Node = root.get_node("GameState")
	var m: Node2D = current_scene as Node2D
	var fx: Dictionary = _setup_chain_fixture(m, true)
	var p: Node2D = fx["player"] as Node2D
	await _wait_frames(3)
	await _trigger_detonate_input(false, "Control_noPause_P03")
	await _wait_frames(45)
	_control_seq = _hop_seq()
	print("HOP_LOG label=Control_noPause_P03 events=", _pop_events)
	_assert(_pop_count == 4 and _control_seq == [1, 2, 3, 4], "Control_noPause_P03: Exact 4-hop sequence [1,2,3,4] (got=%s)" % str(_control_seq))
	_assert(int(gs.get("total_kills")) == 1 and is_equal_approx(float(p.get("hp")), 53.0), "Control_noPause_P03: 1 kill & HP 53 (kills=%d hp=%.1f)" % [int(gs.get("total_kills")), float(p.get("hp"))])
	var any_paused: bool = false
	for ev in _pop_events:
		if bool(ev["paused"]):
			any_paused = true
	_assert(not any_paused, "Control_noPause_P03: No pop emitted while paused")


func _run_pause_case(label: String, use_rmb: bool, pause_after_hops: int, with_p03: bool) -> void:
	var gs: Node = root.get_node("GameState")
	var m: Node2D = current_scene as Node2D
	var fx: Dictionary = _setup_chain_fixture(m, with_p03)
	var p: Node2D = fx["player"] as Node2D
	var en: Node2D = fx["enemy"] as Node2D
	await _wait_frames(3)

	await _trigger_detonate_input(use_rmb, label)
	await _wait_for_hop(pause_after_hops, 60)
	_assert(_pop_count >= 1 and _pop_count < 4, "%s: Chain genuinely started before pause (pops=%d)" % [label, _pop_count])

	await _key(KEY_ESCAPE)
	_assert(paused, "%s: Esc actually paused SceneTree" % label)
	var pops_at_pause: int = _pop_count
	var hp_at_pause: float = float(p.get("hp"))
	var kills_at_pause: int = int(gs.get("total_kills"))
	var en_hp_at_pause: float = float(en.get("hp")) if is_instance_valid(en) else -1.0
	var elapsed_at_pause: float = float(gs.get("elapsed_time"))
	var cd_at_pause: float = float(p.get("_detonate_cd_timer"))

	# Wait 2.0 real seconds (120 frames at fixed-fps 60) while paused
	await _wait_frames(120)

	_assert(_pop_count == pops_at_pause, "%s: No chain pops during 2s pause (%d -> %d)" % [label, pops_at_pause, _pop_count])
	_assert(is_equal_approx(float(p.get("hp")), hp_at_pause), "%s: Player HP unchanged during pause (%.1f -> %.1f)" % [label, hp_at_pause, float(p.get("hp"))])
	_assert(int(gs.get("total_kills")) == kills_at_pause, "%s: Kills unchanged during pause (%d -> %d)" % [label, kills_at_pause, int(gs.get("total_kills"))])
	var en_hp_after_wait: float = float(en.get("hp")) if is_instance_valid(en) else -1.0
	_assert(is_equal_approx(en_hp_after_wait, en_hp_at_pause), "%s: Enemy HP unchanged during pause (%.1f -> %.1f)" % [label, en_hp_at_pause, en_hp_after_wait])
	_assert(is_equal_approx(float(gs.get("elapsed_time")), elapsed_at_pause), "%s: elapsed_time frozen during pause" % label)
	_assert(is_equal_approx(float(p.get("_detonate_cd_timer")), cd_at_pause), "%s: detonate CD frozen during pause" % label)

	await _key(KEY_ESCAPE)
	_assert(not paused, "%s: Esc resumed SceneTree" % label)
	await _wait_frames(45)

	var seq: Array[int] = _hop_seq()
	print("HOP_LOG label=%s events=%s" % [label, str(_pop_events)])
	_assert(_pop_count == 4 and seq == _control_seq, "%s: Exactly 4 pops matching control seq %s (got=%s)" % [label, str(_control_seq), str(seq)])
	_assert(int(gs.get("total_kills")) == 1, "%s: Exactly 1 kill after resume (got=%d)" % [label, int(gs.get("total_kills"))])
	var expect_hp: float = 53.0 if with_p03 else 50.0
	_assert(is_equal_approx(float(p.get("hp")), expect_hp), "%s: Final HP == %.0f (got=%.1f)" % [label, expect_hp, float(p.get("hp"))])


func _run_multi_pause_case() -> void:
	var label: String = "Space_MultiPause_P03"
	var gs: Node = root.get_node("GameState")
	var m: Node2D = current_scene as Node2D
	var fx: Dictionary = _setup_chain_fixture(m, true)
	var p: Node2D = fx["player"] as Node2D
	await _wait_frames(3)
	await _trigger_detonate_input(false, label)
	await _wait_for_hop(1, 30)
	_assert(_pop_count == 1, "%s: Reached hop 1 before first pause (got=%d)" % [label, _pop_count])
	await _key(KEY_ESCAPE)
	var p1: int = _pop_count
	await _wait_frames(60)
	_assert(paused and _pop_count == p1, "%s: Frozen during first 1s pause (%d -> %d)" % [label, p1, _pop_count])
	await _key(KEY_ESCAPE)
	await _wait_for_hop(2, 30)
	_assert(_pop_count >= 2 and _pop_count < 4, "%s: Reached hop 2..3 before second pause (got=%d)" % [label, _pop_count])
	await _key(KEY_ESCAPE)
	var p2: int = _pop_count
	await _wait_frames(60)
	_assert(paused and _pop_count == p2, "%s: Frozen during second 1s pause (%d -> %d)" % [label, p2, _pop_count])
	await _key(KEY_ESCAPE)
	await _wait_frames(45)
	var seq: Array[int] = _hop_seq()
	print("HOP_LOG label=%s events=%s" % [label, str(_pop_events)])
	_assert(_pop_count == 4 and seq == _control_seq and int(gs.get("total_kills")) == 1 and is_equal_approx(float(p.get("hp")), 53.0), "%s: Completed [1,2,3,4], 1 kill, 53 HP (seq=%s kills=%d hp=%.1f)" % [label, str(seq), int(gs.get("total_kills")), float(p.get("hp"))])


func _run() -> void:
	_is_windowed = (DisplayServer.get_name() != "headless")
	print("=== M3.2.1 P0-01 PAUSE CHAIN VERIFICATION START display=%s windowed=%s ===" % [DisplayServer.get_name(), str(_is_windowed)])
	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")
	bus.fragment_chain_exploded.connect(func(idx: int, _pos: Vector2) -> void:
		_pop_count += 1
		_pop_events.append({"idx": idx, "paused": paused, "t": snappedf(float(gs.get("elapsed_time")), 0.001)})
	)

	var m: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(m)
	current_scene = m
	await _wait_frames(4)

	# Control run (no pause)
	await _run_unpaused_control()

	# Pause after hop 1, 2, 3 (Space & RMB, with/without P03)
	await _run_pause_case("Space_hop1_P03", false, 1, true)
	await _run_pause_case("Space_hop2_P03", false, 2, true)
	await _run_pause_case("Space_hop3_P03", false, 3, true)
	await _run_pause_case("RMB_hop2_P03", true, 2, true)
	await _run_pause_case("Space_hop2_noP03", false, 2, false)
	await _run_multi_pause_case()

	# 01.3: Intermission mid-chain aborts cleanly (MUST assert 0 < pops < 4 first!)
	var fx_int: Dictionary = _setup_chain_fixture(current_scene as Node2D, true)
	await _wait_frames(3)
	await _trigger_detonate_input(false, "Interrupt_Intermission")
	await _wait_for_hop(1, 30)
	_assert(_pop_count > 0 and _pop_count < 4, "Interrupt_Intermission: Active chain started before transition (pops=%d events=%s)" % [_pop_count, str(_pop_events)])
	var pops_before_int: int = _pop_count
	bus.wave_cleared.emit(1)
	await _wait_frames(40)
	_assert(_pop_count == pops_before_int and int(gs.get("total_kills")) == 0 and is_equal_approx(float(fx_int["player"].get("hp")), 50.0), "Mid-chain intermission stops remaining pops (%d -> %d)" % [pops_before_int, _pop_count])

	# 01.3: F1 restart mid-chain (while paused)
	await _key(KEY_F1)
	await _wait_frames(4)
	_setup_chain_fixture(current_scene as Node2D, true)
	await _wait_frames(3)
	await _trigger_detonate_input(false, "Interrupt_F1_fromPause")
	await _wait_for_hop(1, 30)
	_assert(_pop_count > 0 and _pop_count < 4, "Interrupt_F1_fromPause: Active chain started before transition (pops=%d events=%s)" % [_pop_count, str(_pop_events)])
	await _key(KEY_ESCAPE)
	var pops_before_f1: int = _pop_count
	await _key(KEY_F1)
	await _wait_frames(40)
	_assert(not paused and is_equal_approx(Engine.time_scale, 1.0), "F1 from pause clears paused & time_scale")
	_assert(_pop_count == pops_before_f1 and int(gs.get("total_kills")) == 0, "F1 mid-chain aborts old chain cleanly (%d -> %d)" % [pops_before_f1, _pop_count])

	# 01.3: Death mid-chain aborts cleanly
	var fx_d: Dictionary = _setup_chain_fixture(current_scene as Node2D, true)
	await _wait_frames(3)
	await _trigger_detonate_input(false, "Interrupt_Death")
	await _wait_for_hop(1, 30)
	_assert(_pop_count > 0 and _pop_count < 4, "Interrupt_Death: Active chain started before transition (pops=%d events=%s)" % [_pop_count, str(_pop_events)])
	var pops_before_d: int = _pop_count
	fx_d["player"].set("_invuln_timer", 0.0)
	fx_d["player"].call(&"take_damage", 999.0)
	await _wait_frames(40)
	_assert(_pop_count == pops_before_d and bool(gs.get("is_game_over")), "Death mid-chain stops remaining pops (%d -> %d)" % [pops_before_d, _pop_count])

	# 01.3: Boss victory mid-chain aborts cleanly & restores time_scale
	await _key(KEY_F1)
	await _wait_frames(4)
	var fx_v: Dictionary = _setup_chain_fixture(current_scene as Node2D, true)
	fx_v["spawner"].call(&"start_wave", 6, gs.call(&"make_boss_port"))
	await _wait_frames(3)
	var boss: Node2D = get_first_node_in_group(&"boss") as Node2D
	await _trigger_detonate_input(false, "Interrupt_BossVictory")
	await _wait_for_hop(1, 30)
	_assert(_pop_count > 0 and _pop_count < 4, "Interrupt_BossVictory: Active chain started before transition (pops=%d events=%s)" % [_pop_count, str(_pop_events)])
	var pops_before_v: int = _pop_count
	if boss != null:
		boss.call(&"take_damage", 99999.0, Vector2.ZERO, &"test")
	var v_deadline_ms: int = Time.get_ticks_msec() + 1500
	while (not bool(gs.get("is_victory")) or not is_equal_approx(Engine.time_scale, 1.0)) and Time.get_ticks_msec() < v_deadline_ms:
		await process_frame
	await _wait_frames(15)
	_assert(_pop_count == pops_before_v and bool(gs.get("is_victory")), "Boss victory mid-chain stops remaining pops (%d -> %d)" % [pops_before_v, _pop_count])
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale restored to 1.0 after Boss death")

	# 01.3: Boss death slow-mo interrupted by F1 does NOT carry over victory to new run
	await _key(KEY_F1)
	await _wait_frames(4)
	var sp_b2: Node2D = current_scene.get_node("TestSpawner") as Node2D
	sp_b2.call(&"stop_wave")
	sp_b2.call(&"start_wave", 6, gs.call(&"make_boss_port"))
	await _wait_frames(3)
	var boss2: Node2D = get_first_node_in_group(&"boss") as Node2D
	if boss2 != null:
		boss2.call(&"take_damage", 99999.0, Vector2.ZERO, &"test")
	await process_frame
	await _key(KEY_F1)
	await _wait_frames(55)
	_assert(not bool(gs.get("is_victory")) and is_equal_approx(Engine.time_scale, 1.0), "F1 during Boss slow-mo does NOT leak victory or time_scale")

	# 01.3: Pause -> return to MainMenu mid-chain aborts cleanly
	_setup_chain_fixture(current_scene as Node2D, true)
	await _wait_frames(3)
	await _trigger_detonate_input(false, "Interrupt_PauseMenu")
	await _wait_for_hop(1, 30)
	_assert(_pop_count > 0 and _pop_count < 4, "Interrupt_PauseMenu: Active chain started before transition (pops=%d events=%s)" % [_pop_count, str(_pop_events)])
	await _key(KEY_ESCAPE)
	var pops_before_m: int = _pop_count
	current_scene.call(&"return_to_main_menu")
	await _wait_frames(40)
	_assert(current_scene.name == "MainMenu" and not paused and _pop_count == pops_before_m, "Pause->MainMenu mid-chain aborts cleanly (%d -> %d)" % [pops_before_m, _pop_count])

	# 01.2: Verify absorption Tween pauses during Esc
	current_scene.call(&"_on_start_pressed")
	await _wait_frames(4)
	var m_abs: Node2D = current_scene as Node2D
	m_abs.get_node("TestSpawner").call(&"stop_wave")
	var p_abs: Node2D = m_abs.get_node("Player") as Node2D
	p_abs.global_position = Vector2.ZERO
	var abs_count: Array[int] = [0]
	bus.fragment_absorbed.connect(func(_c: int, _v: int) -> void: abs_count[0] += 1)
	var fpack2: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var fa: Node2D = fpack2.instantiate() as Node2D
	fa.position = Vector2(40, 0)
	m_abs.get_node("FragmentsContainer").add_child(fa)
	fa.call(&"setup", 2, 1, Vector2.ZERO, false)
	if fa.get("_active_tween") != null:
		(fa.get("_active_tween") as Tween).kill()
	fa.set("is_ejecting", false)
	fa.set("is_pickup_locked", false)
	fa.global_position = Vector2(40, 0)
	await _wait_frames(3)
	await _key(KEY_ESCAPE)
	var abs_at_p: int = abs_count[0]
	await _wait_frames(30)
	_assert(abs_count[0] == abs_at_p, "Absorption tween frozen during Esc pause (%d -> %d)" % [abs_at_p, abs_count[0]])
	await _key(KEY_ESCAPE)
	var abs_t_end: float = float(gs.get("elapsed_time")) + 0.55
	var abs_guard: int = 0
	while float(gs.get("elapsed_time")) < abs_t_end and abs_count[0] < abs_at_p + 1 and abs_guard < 400:
		await process_frame
		abs_guard += 1
	_assert(abs_count[0] == abs_at_p + 1, "Absorption tween completes after resume (%d -> %d)" % [abs_at_p, abs_count[0]])

	print("=== M3.2.1 P0-01 PAUSE CHAIN SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _failures.is_empty() else 1)
