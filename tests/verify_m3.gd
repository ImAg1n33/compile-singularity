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
	print("=== M3 FINAL STAGE VERIFICATION START ===")

	var game_state: Node = root.get_node("GameState")
	var signal_bus: Node = root.get_node("SignalBus")
	var audio_mgr: Node = root.get_node("AudioManager")

	# 1. AudioManager SFX bank & mute toggle
	var expected_sfx: Array[StringName] = [
		&"shoot_blank", &"shoot_red", &"shoot_blue", &"shoot_purple",
		&"explode", &"evolve", &"singularity", &"boss_laser_warn",
		&"boss_laser_fire", &"boss_phase", &"victory", &"defeat"
	]
	var streams_dict: Dictionary = audio_mgr.get("_streams")
	for sfx in expected_sfx:
		_assert(streams_dict.has(sfx) and streams_dict[sfx] != null, "AudioManager generated SFX: %s" % String(sfx))

	_assert(not bool(audio_mgr.get("is_muted")), "AudioManager starts unmuted")
	audio_mgr.call(&"play_sfx", &"boss_laser_warn", 1.0, -18.0)
	audio_mgr.call(&"play_sfx", &"singularity", 1.0, -18.0)
	audio_mgr.call(&"toggle_mute")
	_assert(bool(audio_mgr.get("is_muted")), "AudioManager toggle_mute -> muted")
	audio_mgr.call(&"play_sfx", &"explode", 1.0, -18.0) # should short-circuit safely
	audio_mgr.call(&"set_muted", false)
	_assert(not bool(audio_mgr.get("is_muted")), "AudioManager set_muted(false) -> unmuted")

	# 2. MainMenu.tscn load & switch to Main.tscn
	var menu_packed: PackedScene = load("res://scenes/ui/MainMenu.tscn") as PackedScene
	_assert(menu_packed != null, "MainMenu.tscn loaded")
	var menu_node: Control = menu_packed.instantiate() as Control
	root.add_child(menu_node)
	current_scene = menu_node
	await process_frame
	await process_frame
	var start_btn: Button = menu_node.get_node("Center/MainVBox/ButtonsRow/StartBtn") as Button
	var mute_btn: Button = menu_node.get_node("Center/MainVBox/ButtonsRow/MuteBtn") as Button
	_assert(start_btn != null and mute_btn != null, "MainMenu StartBtn and MuteBtn exist")
	audio_mgr.call(&"set_muted", true)
	await process_frame
	_assert(mute_btn.text == "音效：关", "MainMenu mute button syncs when muted")
	audio_mgr.call(&"set_muted", false)
	await process_frame
	_assert(mute_btn.text == "音效：开", "MainMenu mute button syncs when unmuted")

	# Switch to Main.tscn
	game_state.call(&"reset_run")
	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	menu_node.queue_free()
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var player: Node2D = main_node.get_node("Player") as Node2D
	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var hud: CanvasLayer = main_node.get_node("BattleHUD") as CanvasLayer
	var intermission_ui: CanvasLayer = main_node.get_node("IntermissionUI") as CanvasLayer
	var pause_menu: CanvasLayer = main_node.get_node("PauseMenu") as CanvasLayer
	var arena_bg: Node2D = main_node.get_node("ArenaBackground") as Node2D
	var frag_container: Node = main_node.get_node("FragmentsContainer")

	_assert(hud.get_node("Root/TutorialPanel").visible, "Wave 1 tutorial banner visible on start")
	_assert(not hud.get_node("Root/BossPanel").visible, "BossPanel hidden before Wave 6")

	# 3. Wave 5 clear -> Intermission -> final Boss port card
	_assert(int(game_state.get("MAX_WAVES")) == 6, "GameState.MAX_WAVES == 6")
	signal_bus.wave_cleared.emit(5)
	await process_frame
	_assert(bool(game_state.get("is_intermission")), "Wave 5 clear enters intermission")
	_assert(bool(intermission_ui.get_node("Overlay").visible), "IntermissionUI visible after Wave 5")
	intermission_ui.call(&"_show_port_step")
	await process_frame
	var cards_row: HBoxContainer = intermission_ui.get_node("Overlay/Center/MainVBox/CardsRow") as HBoxContainer
	_assert(cards_row.get_child_count() == 1, "Wave 5->6 port step shows single final Boss confirmation card")

	# 4. Enter Wave 6 Boss battle (verify zero origin damage)
	player.global_position = Vector2.ZERO
	intermission_ui.get_node("Overlay").visible = false
	var boss_port: Resource = game_state.call(&"make_boss_port")
	signal_bus.intermission_completed.emit(boss_port)
	await process_frame
	await process_frame

	var bosses: Array[Node] = get_nodes_in_group(&"boss")
	_assert(bosses.size() == 1, "Boss spawned in Wave 6")
	if bosses.is_empty():
		print("=== M3 VERIFICATION ABORTED: no boss ===")
		quit(1)
		return
	var boss: Node2D = bosses[0] as Node2D
	_assert(boss.global_position.distance_to(Vector2(0.0, -290.0)) < 10.0, "Boss spawned at upper center (0, -290)")
	_assert(bool(hud.get_node("Root/BossPanel").visible), "BossPanel visible after Boss spawns")
	for i in range(15):
		await physics_frame
	_assert(is_equal_approx(float(player.get("hp")), 100.0), "Player at (0,0) took ZERO idle origin damage on Boss spawn")

	# 5. Boss takes full fragment chain explosion damage
	var frag_packed: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var hp_before_blast: float = float(boss.get("hp"))
	var frag: Node2D = frag_packed.instantiate() as Node2D
	frag.position = boss.global_position + Vector2(30.0, 0.0)
	frag_container.add_child(frag)
	frag.call(&"setup", 1, 1, Vector2.ZERO, false) # Red fragment
	var chain_state: Dictionary = {"count": 0}
	frag.call(&"trigger_detonation", chain_state)
	await process_frame
	var hp_after_blast: float = float(boss.get("hp"))
	_assert(hp_after_blast < hp_before_blast - 40.0, "Fragment chain explosion deals full damage to Boss (%.1f -> %.1f)" % [hp_before_blast, hp_after_blast])
	_assert(int(game_state.get("max_chain_count")) >= 1, "GameState tracks max_chain_count")

	# 6. P1 -> P2 (BossLaserHazard un-clearable) -> P3 (firewall shrinks to 0.18) + escorts
	boss.call(&"take_damage", float(boss.get("max_hp")) * 0.34, Vector2.ZERO, &"test") # should drop into P2 (<70%%)
	_assert(int(boss.get("phase")) == 2, "Boss transitioned to P2 (phase=%d)" % int(boss.get("phase")))
	boss.call(&"_fire_crossing_lasers")
	await process_frame
	var hazards: Array[Node] = get_nodes_in_group(&"boss_hazards")
	_assert(hazards.size() >= 1, "P2 spawned BossLaserHazard")
	if not hazards.is_empty():
		_assert(not hazards[0].is_in_group(&"enemy_bullets"), "BossLaserHazard NOT in enemy_bullets (un-clearable)")

	boss.call(&"take_damage", float(boss.get("max_hp")) * 0.36, Vector2.ZERO, &"test") # should drop into P3 (<35%%)
	_assert(int(boss.get("phase")) == 3, "Boss transitioned to P3 (phase=%d)" % int(boss.get("phase")))
	for f in range(40):
		await physics_frame
	_assert(float(arena_bg.get("firewall_inset_ratio")) > 0.02, "P3 shrinking firewall active (inset=%.3f)" % float(arena_bg.get("firewall_inset_ratio")))

	# Escort squad spawn distance >= 280px
	spawner.call(&"spawn_escort_squad", Vector2(738.0, 492.0))
	for s in range(40):
		await physics_frame
	var escort_ok: bool = true
	var escort_count: int = 0
	for n in get_nodes_in_group(&"enemies"):
		if is_instance_valid(n) and not n.is_in_group(&"boss"):
			escort_count += 1
			if (n as Node2D).global_position.distance_to(player.global_position) < 250.0:
				escort_ok = false
	_assert(escort_count >= 1, "Boss escort squad spawned (count=%d)" % escort_count)
	_assert(escort_ok, "Boss escorts spawned safely away from player")

	# 7. PauseMenu toggle & clean resume
	pause_menu.call(&"open_pause")
	_assert(paused, "PauseMenu pauses SceneTree")
	_assert(bool(pause_menu.get_node("Overlay").visible), "PauseMenu overlay visible")
	pause_menu.call(&"close_pause")
	_assert(not paused, "PauseMenu resumes SceneTree")
	_assert(not bool(pause_menu.get_node("Overlay").visible), "PauseMenu overlay hidden")

	# 8. Boss defeat slow-mo -> Engine.time_scale == 1.0 + VictoryOverlay stats
	var got_boss_defeated: Array[bool] = [false]
	var got_game_victory: Array[bool] = [false]
	signal_bus.boss_defeated.connect(func() -> void: got_boss_defeated[0] = true)
	signal_bus.game_victory.connect(func() -> void: got_game_victory[0] = true)

	boss.call(&"take_damage", 9999.0, Vector2.ZERO, &"test")
	_assert(bool(game_state.get("is_victory")), "Boss defeat marks GameState.is_victory")
	# Wait real-time > 0.7s for 0.6s slow-mo timer to finish
	var wait_timer: SceneTreeTimer = create_timer(0.85, true, false, true)
	await wait_timer.timeout
	await process_frame

	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale restored to 1.0 after Boss death slow-mo (got=%.2f)" % Engine.time_scale)
	_assert(got_boss_defeated[0], "boss_defeated signal emitted")
	_assert(got_game_victory[0], "game_victory signal emitted")
	_assert(bool(hud.get_node("Root/VictoryOverlay").visible), "VictoryOverlay visible after Boss defeat")
	_assert(not bool(hud.get_node("Root/BossPanel").visible), "BossPanel hidden after Boss defeat")

	# 9. Clean restart state reset
	game_state.call(&"reset_run")
	_assert(not bool(game_state.get("is_victory")), "reset_run clears is_victory")
	_assert(not bool(game_state.get("is_game_over")), "reset_run clears is_game_over")
	_assert(int(game_state.get("current_wave")) == 1, "reset_run resets current_wave to 1")
	_assert(int(game_state.get("max_chain_count")) == 0, "reset_run resets max_chain_count to 0")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale == 1.0 after reset_run")
	_assert(not paused, "SceneTree not paused after reset_run")

	print("=== M3 VERIFICATION SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _failures.is_empty() else 1)
