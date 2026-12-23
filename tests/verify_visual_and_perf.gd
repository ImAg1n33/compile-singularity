extends SceneTree

# M3.2 Windowed Screenshot Capture (1280x720 & 1920x1080) + 70-enemy / 100-fragment Render Perf Benchmark (A-B-B-A)
# MUST be run WITHOUT --headless to capture genuine rendered frames & timings.
# Output directory priority: -- --out=<dir> -> env SINGULARITY_SHOT_DIR -> user://m3_2_visual_shots

var _shot_dir: String = ""


func _init() -> void:
	call_deferred("_run_visual_and_perf")


func _resolve_shot_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	var env_dir: String = OS.get_environment("SINGULARITY_SHOT_DIR")
	if not env_dir.is_empty():
		return env_dir
	return ProjectSettings.globalize_path("user://m3_2_visual_shots")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _save_shot(filename: String) -> void:
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var path: String = _shot_dir.path_join(filename)
		var err: int = img.save_png(path)
		print("[SHOT] %s size=%dx%d err=%d" % [filename, img.get_width(), img.get_height(), err])
	else:
		print("[SHOT_FAIL] %s (null image)" % filename)


func _clear_arena(main_node: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in main_node.get_node("ProjectilesContainer").get_children():
		c.free()
	for c in main_node.get_node("VFXContainer").get_children():
		c.free()


func _percentile(sorted_vals: Array[float], pct: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx: int = clampi(int(roundf((pct / 100.0) * float(sorted_vals.size() - 1))), 0, sorted_vals.size() - 1)
	return sorted_vals[idx]


func _measure_preview_perf(main_node: Node2D, player: Node2D, frag_container: Node, enemy_container: Node, enabled: bool) -> Dictionary:
	var gs: Node = root.get_node("GameState")
	gs.set("chain_preview_enabled", enabled)
	_clear_arena(main_node)
	var enemy_packed: PackedScene = load("res://scenes/enemies/BaseEnemy.tscn") as PackedScene
	var frag_packed: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var brute_data: Resource = load("res://resources/enemies/enemy_brute.tres")

	player.global_position = Vector2.ZERO
	player.set("_detonate_cd_timer", 0.0)
	player.set("_targeted_fragment", null)

	# 70 enemies in ring (frozen physics so all 70 survive benchmark)
	for i in range(70):
		var a: float = TAU * float(i) / 70.0
		var r: float = 220.0 + float(i % 4) * 55.0
		var e: Node2D = enemy_packed.instantiate() as Node2D
		e.position = Vector2.from_angle(a) * r
		enemy_container.add_child(e)
		e.call(&"setup", brute_data, false)
		e.set_physics_process(false)

	# 100 fragments clustered around player (long lifetime so all 100 survive benchmark)
	for i in range(100):
		var a2: float = TAU * float(i) / 100.0
		var r2: float = 95.0 + float(i % 5) * 32.0
		var f: Node2D = frag_packed.instantiate() as Node2D
		f.position = Vector2.from_angle(a2) * r2
		frag_container.add_child(f)
		f.call(&"setup", 2 if i % 2 == 0 else 1, 1, Vector2.ZERO, false)
		if f.get("_active_tween") != null:
			(f.get("_active_tween") as Tween).kill()
		f.set("is_ejecting", false)
		f.set("_life_timer", 9999.0)
		f.set("is_pickup_locked", false)
		f.global_position = Vector2.from_angle(a2) * r2

	await _wait_frames(30) # warmup
	var times_ms: Array[float] = []
	var prev_usec: int = Time.get_ticks_usec()
	for i in range(180):
		await process_frame
		var now_usec: int = Time.get_ticks_usec()
		times_ms.append(float(now_usec - prev_usec) / 1000.0)
		prev_usec = now_usec
	times_ms.sort()
	return {
		"enabled": enabled,
		"p50": _percentile(times_ms, 50.0),
		"p95": _percentile(times_ms, 95.0),
		"n": times_ms.size(),
		"alive_e": get_nodes_in_group(&"enemies").size(),
		"alive_f": get_nodes_in_group(&"fragments").size(),
	}


func _run_visual_and_perf() -> void:
	_shot_dir = _resolve_shot_dir()
	var dir_err: int = DirAccess.make_dir_recursive_absolute(_shot_dir)
	print("=== M3.2 VISUAL SCREENSHOTS & RENDER PERF START ===")
	print("SHOT_DIR=%s err=%d" % [_shot_dir, dir_err])

	var display_server: String = DisplayServer.get_name()
	print("DISPLAY_SERVER=%s" % display_server)
	if display_server == "headless":
		print("[SKIP] Cannot capture rendered screenshots or perf in headless mode.")
		quit(2)
		return

	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")

	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(4)

	# 1. MainMenu
	var menu: Control = (load("res://scenes/ui/MainMenu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await _save_shot("01_mainmenu_1280.png")
	menu.queue_free()
	await _wait_frames(2)

	# Load Main
	gs.call(&"reset_run")
	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await _wait_frames(4)
	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var player: Node2D = main_node.get_node("Player") as Node2D
	var cam: Camera2D = main_node.get_node("Camera2D") as Camera2D
	var hud: CanvasLayer = main_node.get_node("BattleHUD") as CanvasLayer
	var intermission: CanvasLayer = main_node.get_node("IntermissionUI") as CanvasLayer
	var pause_menu: CanvasLayer = main_node.get_node("PauseMenu") as CanvasLayer
	var frag_container: Node = main_node.get_node("FragmentsContainer")
	var enemy_container: Node = main_node.get_node("EnemiesContainer")
	spawner.call(&"stop_wave")
	_clear_arena(main_node)

	# 2. Blank core P04/P08/P10 patch card (verify P08 says Blank stays 75px)
	bus.fragment_absorbed.emit(2, 13)
	player.set("hp", 42.0)
	gs.set("is_intermission", true)
	intermission.call(&"open_intermission", 1)
	var cards: Array = intermission.get("_patch_choices")
	var catalog: Array = gs.get("_patch_catalog")
	for i in range(3):
		cards[i] = catalog[[3, 7, 9][i]] # P04, P08, P10
	intermission.call(&"_show_patch_step", 1)
	await _save_shot("02_patch_p04_p08_blank_1280.png")

	# 3. Install P04 during intermission -> T1 blue port page (NO CompileBanner behind UI)
	await create_timer(0.22, true, false, true).timeout
	intermission.get_node("Overlay/Center/MainVBox/CardsRow").get_child(0).get_child(0).get_child(-1).pressed.emit()
	await _save_shot("03_after_p04_no_banner_1280.png")
	print("[CHECK] after_p04_banner_visible=%s form=%s" % [str(hud.get_node("Root/CompileBanner").visible), String(gs.get("current_form").form_id)])

	# 4. T1 Blue P08 card copy
	intermission.call(&"open_intermission", 2)
	var cards_t1: Array = intermission.get("_patch_choices")
	for i in range(3):
		cards_t1[i] = catalog[[7, 0, 1][i]] # P08, P01, P02
	intermission.call(&"_show_patch_step", 2)
	await _save_shot("04_patch_p08_t1blue_1280.png")

	# 5. 4-card bounty patch page at max tier (1280 & 1920)
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(2, 30)
	bus.fragment_absorbed.emit(1, 23)
	gs.set("is_intermission", true)
	gs.set("next_patch_choice_count", 4)
	intermission.call(&"open_intermission", 4)
	await _save_shot("05_bounty_4card_1280.png")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _save_shot("05b_bounty_4card_1920.png")
	DisplayServer.window_set_size(Vector2i(1280, 720))

	# 6. Boss confirm card
	intermission.call(&"open_intermission", 5)
	intermission.call(&"_show_port_step")
	await _save_shot("06_boss_confirm_1280.png")
	intermission.get_node("Overlay").visible = false
	gs.set("is_intermission", false)

	# 7. After-fix Boss shots: entry, upper P2 laser, corners, bottom dodge with max-tier hint, full charge sequence (1280 & 1920)
	_clear_arena(main_node)
	Engine.time_scale = 1.0
	spawner.call(&"start_wave", 6, gs.call(&"make_boss_port"))
	var boss: Node2D = get_first_node_in_group(&"boss") as Node2D
	boss.set_physics_process(false)
	boss.global_position = Vector2(0.0, -290.0)
	player.global_position = Vector2(0.0, 0.0)
	cam.call(&"snap_to_target")
	await _wait_frames(4)
	await _save_shot("after_boss_entry_1280.png")
	var b_s1: Vector2 = boss.get_global_transform_with_canvas().origin
	print("[BOSS_AFTER_1280_ENTRY] boss=%s inside_vp=%s panel=%s dock=%d" % [str(b_s1), str(Rect2(Vector2.ZERO, root.get_visible_rect().size).has_point(b_s1)), str(hud.get_node("Root/BossPanel").get_global_rect()), int(hud.get("_boss_dock"))])

	boss.call(&"take_damage", float(boss.get("max_hp")) * 0.36, Vector2.ZERO, &"test")
	boss.call(&"_fire_crossing_lasers")
	await _save_shot("after_boss_p2_1280.png")

	boss.global_position = Vector2(-360.0, -240.0)
	await _save_shot("after_boss_corner_ul_1280.png")

	boss.global_position = Vector2(360.0, -240.0)
	await _save_shot("after_boss_corner_ur_1280.png")

	# W5 evolve -> Boss wave bottom dodge with max-tier hint active -> TutorialPanel auto-hides cleanly!
	hud.call(&"_show_max_tier_hint")
	boss.global_position = Vector2(0.0, 260.0)
	player.global_position = Vector2(0.0, 0.0)
	cam.call(&"snap_to_target")
	hud.set("_boss_dock_cooldown", 0.0)
	await _wait_frames(4)
	await _save_shot("after_boss_bottom_hint_dodge_1280.png")
	print("[BOSS_AFTER_1280_BOTTOM] dock=%d tut_visible=%s tut_hidden_occ=%s panel=%s" % [int(hud.get("_boss_dock")), str(hud.get_node("Root/TutorialPanel").visible), str(hud.get("_tutorial_hidden_by_occlusion")), str(hud.get_node("Root/BossPanel").get_global_rect())])

	# Charge sequence (telegraph -> dash -> end)
	boss.global_position = Vector2(0.0, -220.0)
	player.global_position = Vector2(0.0, 120.0)
	cam.call(&"snap_to_target")
	boss.call(&"_start_telegraphed_charge")
	await _save_shot("after_boss_charge_telegraph_1280.png")
	boss.set("_charge_state", 2)
	boss.set("_charge_timer", 0.4)
	boss.global_position = Vector2(0.0, 20.0)
	await _save_shot("after_boss_charge_dashing_1280.png")
	boss.set("_charge_state", 0)
	boss.global_position = Vector2(0.0, 180.0)
	await _save_shot("after_boss_charge_end_1280.png")

	# 1920x1080 Boss entry, corners, bottom dodge, P2 & P3 firewall
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	boss.global_position = Vector2(0.0, -290.0)
	player.global_position = Vector2(0.0, 0.0)
	cam.call(&"snap_to_target")
	hud.set("_boss_dock_cooldown", 0.0)
	await _wait_frames(4)
	await _save_shot("after_boss_p2_1920.png")
	boss.global_position = Vector2(0.0, 280.0)
	hud.set("_boss_dock_cooldown", 0.0)
	await _wait_frames(4)
	await _save_shot("after_boss_bottom_dodge_1920.png")
	boss.global_position = Vector2(-360.0, -240.0)
	hud.set("_boss_dock_cooldown", 0.0)
	await _wait_frames(4)
	await _save_shot("after_boss_corner_ul_1920.png")
	boss.global_position = Vector2(360.0, -240.0)
	await _wait_frames(3)
	await _save_shot("after_boss_corner_ur_1920.png")
	boss.global_position = Vector2(0.0, -290.0)
	boss.call(&"take_damage", float(boss.get("max_hp")) * 0.34, Vector2.ZERO, &"test")
	boss.set("_firewall_inset", 0.18)
	bus.boss_firewall_changed.emit(0.18)
	await _save_shot("after_boss_p3_1920.png")
	DisplayServer.window_set_size(Vector2i(1280, 720))

	# 8. PauseMenu & Victory overlay
	pause_menu.call(&"open_pause")
	await _save_shot("09_pause_1280.png")
	pause_menu.call(&"close_pause")

	bus.game_victory.emit()
	await _save_shot("10_victory_1280.png")
	main_node.get_node("BattleHUD/Root/VictoryOverlay").visible = false
	gs.set("is_victory", false)

	# 9. Render performance benchmark: A-B-B-A (70 enemies + 100 fragments fully alive)
	player.get_node("WeaponMount").get_child(0).set_process(false)
	for b in [false, true, true, false]:
		seed(99)
		var res: Dictionary = await _measure_preview_perf(main_node, player, frag_container, enemy_container, b)
		print("PERF_ABBA enabled=%s n=%d aliveE=%d aliveF=%d P50=%.3fms P95=%.3fms" % [
			str(res["enabled"]), int(res["n"]), int(res["alive_e"]), int(res["alive_f"]), float(res["p50"]), float(res["p95"])
		])
		if b and not FileAccess.file_exists(_shot_dir.path_join("11_pressure_preview_1280.png")):
			await _save_shot("11_pressure_preview_1280.png")

	print("=== M3.2 VISUAL SCREENSHOTS & RENDER PERF COMPLETE ===")
	Engine.time_scale = 1.0
	quit(0)
