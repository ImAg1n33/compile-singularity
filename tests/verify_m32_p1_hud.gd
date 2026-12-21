extends SceneTree

# M3.2 P1-03 Verification:
# 1. BossPanel never overlaps Boss core/telegraphs (entry, upper patrol, P2 laser, charge, corners) or other HUD widgets at 1280x720 & 1920x1080.
# 2. Bottom <-> Top dynamic dodge with hysteresis works when Boss approaches bottom center, without jitter during camera shake.
# 3. P04 evolution during intermission updates form/overload UI WITHOUT showing CompileBanner or TutorialPanel behind IntermissionUI; max-tier hint defers cleanly to wave start.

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
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _boss_rect_unshaken(boss: Node2D, cam: Camera2D) -> Rect2:
	var scr: Vector2 = boss.get_global_transform_with_canvas().origin
	if cam != null:
		scr -= cam.offset * cam.zoom
	return Rect2(scr - Vector2(74.0, 74.0), Vector2(148.0, 148.0))


func _check_hud_no_overlap(hud: CanvasLayer, label: String) -> void:
	var bp: Control = hud.get_node("Root/BossPanel") as Control
	var bp_r: Rect2 = bp.get_global_rect()
	var others: Array[Array] = [
		["TopPanel", hud.get_node("Root/TopPanel") as Control],
		["DetonatePanel", hud.get_node("Root/DetonatePanel") as Control],
		["PatchesLabel", hud.get_node("Root/PatchesLabel") as Control],
		["HelpLabel", hud.get_node("Root/HelpLabel") as Control],
	]
	var tut: Control = hud.get_node("Root/TutorialPanel") as Control
	if tut.visible:
		others.append(["TutorialPanel", tut])
	for pair in others:
		var ctrl: Control = pair[1] as Control
		var r: Rect2 = ctrl.get_global_rect()
		_assert(not bp_r.intersects(r), "03: %s BossPanel %s does NOT overlap %s %s" % [label, str(bp_r), String(pair[0]), str(r)])


func _run() -> void:
	print("=== M3.2 P1-03 HUD & BANNER VERIFICATION START ===")
	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")

	var res_list: Array[Vector2i] = [Vector2i(1280, 720)]
	var is_windowed: bool = (DisplayServer.get_name() != "headless")
	if is_windowed:
		res_list.append(Vector2i(1920, 1080))
		DisplayServer.window_set_size(Vector2i(1280, 720))

	gs.call(&"reset_run")
	var m: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(m)
	current_scene = m
	await _wait_frames(4)
	var sp: Node2D = m.get_node("TestSpawner") as Node2D
	var p: Node2D = m.get_node("Player") as Node2D
	var cam: Camera2D = m.get_node("Camera2D") as Camera2D
	var hud: CanvasLayer = m.get_node("BattleHUD") as CanvasLayer
	var iu: CanvasLayer = m.get_node("IntermissionUI") as CanvasLayer
	sp.call(&"stop_wave")

	# 1. P04 evolution during intermission: NO CompileBanner & NO premature max-tier hint
	var p04: Resource = null
	for pt in gs.get("_patch_catalog"):
		if pt.patch_id == &"P04": p04 = pt

	# T0 -> T1 via P04 during intermission
	bus.fragment_absorbed.emit(2, 13)
	await process_frame
	gs.set("is_intermission", true)
	iu.call(&"open_intermission", 1)
	await _wait_frames(3)
	gs.call(&"install_patch", p04)
	await _wait_frames(4)
	_assert(not hud.get_node("Root/CompileBanner").visible, "03.3: T1 P04 during intermission does NOT show CompileBanner")
	_assert(String(hud.get_node("Root/TopPanel/TopMargin/TopVBox/StatusRow/FormLabel").text).contains("幽蓝"), "03.3: FormLabel updated during intermission")

	# T1 -> T2 via P04 during intermission -> max-tier hint deferred until wave_started
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(2, 22) # 22 < 24 threshold, so P04 (24->19) triggers T1->T2 during intermission!
	await process_frame
	gs.set("is_intermission", true)
	hud.get_node("Root/TutorialPanel").visible = false
	hud.set("_max_tier_hint_shown", false)
	hud.set("_pending_max_tier_hint", false)
	gs.call(&"install_patch", p04)
	await _wait_frames(4)
	_assert(not hud.get_node("Root/CompileBanner").visible, "03.3: T2 P04 during intermission does NOT show CompileBanner")
	_assert(not hud.get_node("Root/TutorialPanel").visible, "03.3: Max-tier hint NOT shown behind IntermissionUI")
	_assert(hud.get_node("Root/TopPanel/TopMargin/TopVBox/OverloadRow").visible, "03.3: OverloadRow visible after T2 P04 compile")
	iu.get_node("Overlay").visible = false
	gs.set("is_intermission", false)
	bus.wave_started.emit(2, 45.0, "test")
	await _wait_frames(3)
	var tut_lbl: Label = hud.get_node("Root/TutorialPanel/TutorialLabel") as Label
	_assert(hud.get_node("Root/TutorialPanel").visible and tut_lbl.text.contains("满阶过载"), "03.3: Deferred max-tier hint appears once combat resumes")

	# 2. Boss HUD non-overlap across resolutions and positions
	sp.call(&"start_wave", 6, gs.call(&"make_boss_port"))
	var boss: Node2D = get_first_node_in_group(&"boss") as Node2D
	boss.set_physics_process(false)
	var bp: Control = hud.get_node("Root/BossPanel") as Control

	for sz in res_list:
		if is_windowed:
			DisplayServer.window_set_size(sz)
			await _wait_frames(4)
		var tag: String = "%dx%d" % [sz.x, sz.y]
		var vp_rect: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var bot_y: float = vp_rect.size.y * 0.5 - 50.0
		var tut_occ_y: float = vp_rect.size.y * 0.5 - 100.0
		var positions: Array[Dictionary] = [
			{"name": "entry", "boss": Vector2(0, -290), "player": Vector2(0, 0), "expect_dock": 0},
			{"name": "upper_left", "boss": Vector2(-360, -240), "player": Vector2(0, 0), "expect_dock": 0},
			{"name": "upper_right", "boss": Vector2(360, -240), "player": Vector2(0, 0), "expect_dock": 0},
			{"name": "bottom_center", "boss": Vector2(0, bot_y), "player": Vector2(0, 0), "expect_dock": 1},
		]
		for cfg in positions:
			boss.global_position = cfg["boss"]
			p.global_position = cfg["player"]
			cam.call(&"snap_to_target")
			hud.set("_boss_dock_cooldown", 0.0)
			await _wait_frames(4)
			var b_scr: Vector2 = hud.call(&"_world_to_unshaken_screen", boss, cam)
			_assert(vp_rect.has_point(b_scr), "03.1: %s %s Boss center %s is INSIDE viewport %s" % [tag, String(cfg["name"]), str(b_scr), str(vp_rect)])
			var dock_now: int = int(hud.get("_boss_dock"))
			_assert(dock_now == int(cfg["expect_dock"]), "03.1: %s %s dock=%d expect=%d" % [tag, String(cfg["name"]), dock_now, int(cfg["expect_dock"])])
			var b_rect: Rect2 = _boss_rect_unshaken(boss, cam)
			var bp_rect: Rect2 = bp.get_global_rect()
			_assert(not bp_rect.intersects(b_rect), "03.1: %s %s BossPanel %s clears Boss %s" % [tag, String(cfg["name"]), str(bp_rect), str(b_rect)])
			_check_hud_no_overlap(hud, tag + "_" + String(cfg["name"]))

		# 3. M3.2.1 P2: W5-evolve -> Boss wave (6s max-tier hint active) -> Boss bottom-center & P2 laser -> auto-hide then restore
		hud.call(&"_show_max_tier_hint")
		boss.global_position = Vector2(0, -290)
		p.global_position = Vector2(0, 0)
		cam.call(&"snap_to_target")
		hud.set("_boss_dock_cooldown", 0.0)
		await _wait_frames(4)
		var tut_ctrl: Control = hud.get_node("Root/TutorialPanel") as Control
		_assert(tut_ctrl.visible, "03.1: %s max-tier hint visible when Boss is top" % tag)
		var rem_before_hide: float = float(hud.get("_tutorial_timer"))
		# Move Boss into bottom-center region that previously overlapped TutorialPanel
		boss.global_position = Vector2(0, tut_occ_y)
		p.global_position = Vector2(0, 0)
		cam.call(&"snap_to_target")
		hud.set("_boss_dock_cooldown", 0.0)
		await _wait_frames(4)
		_assert(not tut_ctrl.visible and bool(hud.get("_tutorial_hidden_by_occlusion")), "03.1: %s TutorialPanel auto-hides when Boss enters bottom occlusion zone" % tag)
		var rem_during_hide: float = float(hud.get("_tutorial_timer"))
		await _wait_frames(15)
		_assert(is_equal_approx(float(hud.get("_tutorial_timer")), rem_during_hide), "03.1: %s TutorialPanel timer pauses while hidden by occlusion" % tag)
		# Move Boss back up -> TutorialPanel restores with remaining duration
		boss.global_position = Vector2(0, -290)
		cam.call(&"snap_to_target")
		hud.set("_boss_dock_cooldown", 0.0)
		await _wait_frames(4)
		_assert(tut_ctrl.visible and not bool(hud.get("_tutorial_hidden_by_occlusion")) and float(hud.get("_tutorial_timer")) <= rem_before_hide + 0.05, "03.1: %s TutorialPanel restores cleanly when Boss leaves bottom" % tag)
		# Verify W5->Boss wave_started does NOT replay max-tier hint once already shown
		bus.wave_started.emit(6, 0.0, "核心杀毒网关")
		await _wait_frames(2)
		_assert(float(hud.get("_tutorial_timer")) <= rem_during_hide + 0.05, "03.3: %s wave_started(6) does NOT replay already-shown max-tier hint" % tag)

		# Camera shake does not cause dock thrashing
		boss.global_position = Vector2(0, -290)
		p.global_position = Vector2(0, 0)
		cam.call(&"snap_to_target")
		hud.set("_boss_dock_cooldown", 0.0)
		await _wait_frames(2)
		var dock_changes: int = 0
		var last_dock: int = int(hud.get("_boss_dock"))
		for f in range(30):
			bus.camera_shake_requested.emit(16.0)
			await process_frame
			var cur_d: int = int(hud.get("_boss_dock"))
			if cur_d != last_dock:
				dock_changes += 1
				last_dock = cur_d
		_assert(dock_changes == 0, "03.1: %s zero dock jitter during 30 frames of heavy camera shake (changes=%d)" % [tag, dock_changes])

	print("=== M3.2 P1-03 HUD & BANNER SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
