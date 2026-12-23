extends SceneTree

# Verification for SettingsManager, SettingsOverlay, Audio Bus layout, and full ZH/EN localization.
# Supports both headless and windowed mode (-- --out=<dir> captures EN screenshots at 1280x720 & 1920x1080).

var _failures: Array[String] = []
var _checks: int = 0
var _shot_dir: String = ""


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run")


func _resolve_shot_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	return ""


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _save_shot(filename: String) -> void:
	if DisplayServer.get_name() == "headless" or _shot_dir.is_empty():
		return
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var path: String = _shot_dir.path_join(filename)
		var err: int = img.save_png(path)
		print("[SHOT] %s size=%dx%d err=%d" % [filename, img.get_width(), img.get_height(), err])


func _check_inside_vp(ctrl: Control, vp_rect: Rect2, label: String) -> void:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return
	var r: Rect2 = ctrl.get_global_rect()
	var ok: bool = r.position.x >= -1.0 and r.position.y >= -1.0 and r.end.x <= vp_rect.size.x + 1.0 and r.end.y <= vp_rect.size.y + 1.0
	_assert(ok, "Layout inside viewport: %s rect=%s vp=%s" % [label, str(r), str(vp_rect.size)])


func _run() -> void:
	print("=== SETTINGS & I18N VERIFICATION START ===")
	_shot_dir = _resolve_shot_dir()
	var is_windowed: bool = (DisplayServer.get_name() != "headless")
	if is_windowed and not _shot_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		DisplayServer.window_set_size(Vector2i(1280, 720))

	var sm: Node = root.get_node("SettingsManager")
	var loc: Node = root.get_node("Locale")
	var audio: Node = root.get_node("AudioManager")
	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")

	# Backup existing user://settings.cfg if present
	var cfg_path: String = "user://settings.cfg"
	var had_cfg: bool = FileAccess.file_exists(cfg_path)
	var backup_text: String = ""
	if had_cfg:
		var f_read: FileAccess = FileAccess.open(cfg_path, FileAccess.READ)
		if f_read != null:
			backup_text = f_read.get_as_text()
			f_read.close()

	# 1. Audio bus topology & DSP effects intact
	var idx_master: int = AudioServer.get_bus_index(&"Master")
	var idx_sfx: int = AudioServer.get_bus_index(&"SFX")
	var idx_wep: int = AudioServer.get_bus_index(&"SFX_Weapon")
	var idx_exp: int = AudioServer.get_bus_index(&"SFX_Explosion")
	var idx_ui: int = AudioServer.get_bus_index(&"SFX_UI")
	var idx_bgm: int = AudioServer.get_bus_index(&"BGM")
	_assert(idx_master == 0 and idx_sfx > 0 and idx_wep > 0 and idx_exp > 0 and idx_ui > 0 and idx_bgm > 0, "All 6 audio buses exist")
	_assert(AudioServer.get_bus_send(idx_wep) == &"SFX", "SFX_Weapon sends to SFX")
	_assert(AudioServer.get_bus_send(idx_exp) == &"SFX", "SFX_Explosion sends to SFX")
	_assert(AudioServer.get_bus_send(idx_ui) == &"SFX", "SFX_UI sends to SFX")
	_assert(AudioServer.get_bus_send(idx_bgm) == &"Master", "BGM sends to Master")
	_assert(AudioServer.get_bus_effect_count(idx_master) >= 1, "Master limiter preserved")
	_assert(AudioServer.get_bus_effect_count(idx_wep) >= 1, "SFX_Weapon LowPass preserved")
	_assert(AudioServer.get_bus_effect_count(idx_exp) >= 2, "SFX_Explosion Compressor + LowPass preserved")
	_assert(AudioServer.get_bus_effect_count(idx_bgm) >= 1 and AudioServer.get_bus_effect(idx_bgm, 0) is AudioEffectLowPassFilter, "BGM LowPass at slot 0 preserved")

	# 2. Deterministic headless defaults & AudioManager / SettingsManager sync
	if not is_windowed:
		_assert(String(sm.get("language")) == "zh", "Headless default language is zh")
	_assert(not bool(audio.get("is_muted")), "AudioManager starts unmuted")

	# 3. Persistence round-trip via temporary test path (plus user://settings.cfg)
	sm.call(&"set_master", 65, true, false)
	sm.call(&"set_bgm", 35, false, false)
	sm.call(&"set_sfx", 50, true, false)
	sm.call(&"set_language", "en", false)
	_assert(bool(audio.get("is_muted")), "SFX mute syncs to AudioManager.is_muted")
	_assert(AudioServer.is_bus_mute(idx_master), "Master bus muted")
	_assert(not AudioServer.is_bus_mute(idx_bgm), "BGM bus remains independently unmuted")
	_assert(AudioServer.is_bus_mute(idx_sfx), "SFX bus muted")

	var save_err: int = int(sm.call(&"save_settings", cfg_path))
	_assert(save_err == OK, "Settings saved to user://settings.cfg")
	# Reset in memory, then reload from disk
	sm.call(&"set_master", 100, false, false)
	sm.call(&"set_bgm", 80, false, false)
	sm.call(&"set_sfx", 100, false, false)
	sm.call(&"set_language", "zh", false)
	var load_err: int = int(sm.call(&"load_settings", cfg_path))
	_assert(load_err == OK, "Settings loaded from user://settings.cfg")
	_assert(int(sm.get("master_volume")) == 65 and bool(sm.get("master_muted")) == true, "Master volume/mute persisted")
	_assert(int(sm.get("bgm_volume")) == 35 and bool(sm.get("bgm_muted")) == false, "BGM volume/mute persisted")
	_assert(int(sm.get("sfx_volume")) == 50 and bool(sm.get("sfx_muted")) == true, "SFX volume/mute persisted")
	_assert(String(sm.get("language")) == "en", "Language persisted")
	_assert(bool(audio.get("is_muted")), "AudioManager mute synced after reload")

	# Restore clean defaults for UI tests
	sm.call(&"set_master", 100, false, false)
	sm.call(&"set_bgm", 80, false, false)
	sm.call(&"set_sfx", 100, false, false)
	sm.call(&"set_language", "en", false)

	# 4. MainMenu + SettingsOverlay + Live ZH/EN toggle + EN 1280x720 screenshot
	var menu: Control = (load("res://scenes/ui/MainMenu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await _wait_frames(4)
	var start_btn: Button = menu.get_node("Center/MainVBox/ButtonsRow/StartBtn") as Button
	var settings_btn: Button = menu.get_node("Center/MainVBox/ButtonsRow/SettingsBtn") as Button
	var mute_compat: Button = menu.get_node("Center/MainVBox/ButtonsRow/MuteBtn") as Button
	var menu_settings: CanvasLayer = menu.get_node("SettingsOverlay") as CanvasLayer
	_assert(start_btn.text == "PLAY", "MainMenu StartBtn shows EN text")
	_assert(settings_btn.text == "SETTINGS", "MainMenu SettingsBtn shows EN text")
	_assert(not mute_compat.visible, "Hidden compat MuteBtn is invisible")
	var vp1280: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_check_inside_vp(start_btn, vp1280, "MainMenu_StartBtn")
	_check_inside_vp(settings_btn, vp1280, "MainMenu_SettingsBtn")
	var diag_rect: Rect2 = (menu.get_node("Center/MainVBox/DiagramCard") as Control).get_global_rect()
	var ctrl_rect: Rect2 = (menu.get_node("Center/MainVBox/ControlLabel") as Control).get_global_rect()
	_assert(not ctrl_rect.intersects(diag_rect), "MainMenu EN ControlLabel clears DiagramCard")
	await _save_shot("en_01_mainmenu_1280.png")

	# Open SettingsOverlay on MainMenu
	settings_btn.pressed.emit()
	await _wait_frames(3)
	_assert(bool(menu_settings.call(&"is_open")), "SettingsOverlay opens from MainMenu")
	_assert(String((menu_settings.get_node("Overlay/Center/Panel/VBox/HeaderRow/TitleLabel") as Label).text) == "SYSTEM SETTINGS", "SettingsOverlay title EN")
	_check_inside_vp(menu_settings.get_node("Overlay/Center/Panel") as Control, vp1280, "SettingsOverlay_Panel_1280")
	await _save_shot("en_02_settings_menu_1280.png")

	# Live toggle to ZH then back to EN inside SettingsOverlay
	(menu_settings.get_node("Overlay/Center/Panel/VBox/LangRow/LangZhBtn") as Button).pressed.emit()
	await _wait_frames(2)
	_assert(String((menu_settings.get_node("Overlay/Center/Panel/VBox/HeaderRow/TitleLabel") as Label).text) == "系统设置", "Live toggle to ZH updates SettingsOverlay")
	_assert(start_btn.text == "开始编译", "Live toggle to ZH updates MainMenu behind overlay")
	(menu_settings.get_node("Overlay/Center/Panel/VBox/LangRow/LangEnBtn") as Button).pressed.emit()
	await _wait_frames(2)
	_assert(start_btn.text == "PLAY", "Live toggle back to EN updates MainMenu")

	# Esc closes SettingsOverlay and restores focus to SettingsBtn
	var esc_ev: InputEventKey = InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.physical_keycode = KEY_ESCAPE
	esc_ev.pressed = true
	menu_settings._unhandled_input(esc_ev)
	await _wait_frames(3)
	_assert(not bool(menu_settings.call(&"is_open")), "Esc closes SettingsOverlay on MainMenu")
	_assert(settings_btn.has_focus(), "Closing SettingsOverlay restores focus to SettingsBtn")

	# 5. Main scene EN HUD, Boss, Intermission (4-patch + 3-port + Boss confirm), Pause + Settings Esc stacking, Overlays
	gs.call(&"reset_run")
	sm.call(&"set_language", "en", false)
	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	menu.queue_free()
	root.add_child(main_node)
	current_scene = main_node
	await _wait_frames(4)

	var sp: Node2D = main_node.get_node("TestSpawner") as Node2D
	var hud: CanvasLayer = main_node.get_node("BattleHUD") as CanvasLayer
	var iu: CanvasLayer = main_node.get_node("IntermissionUI") as CanvasLayer
	var pm: CanvasLayer = main_node.get_node("PauseMenu") as CanvasLayer
	sp.call(&"stop_wave")

	# Evolve to T2 blue + start Boss wave
	bus.fragment_absorbed.emit(2, 15)
	await _wait_frames(2)
	bus.fragment_absorbed.emit(2, 30)
	await _wait_frames(2)
	sp.call(&"start_wave", 6, gs.call(&"make_boss_port"))
	await _wait_frames(4)

	var bp: Control = hud.get_node("Root/BossPanel") as Control
	var det: Control = hud.get_node("Root/DetonatePanel") as Control
	var help: Control = hud.get_node("Root/HelpLabel") as Control
	_assert(String((hud.get_node("Root/TopPanel/TopMargin/TopVBox/StatusRow/FormLabel") as Label).text).contains("APEX BLUE"), "BattleHUD FormLabel localized in EN")
	_assert(String((hud.get_node("Root/BossPanel/BossMargin/BossVBox/BossTopRow/BossNameLabel") as Label).text).contains("CORE AV GATEWAY"), "BossNameLabel localized in EN")
	_assert(not bp.get_global_rect().intersects(det.get_global_rect()), "EN 1280 BossPanel clears DetonatePanel")
	_assert(not bp.get_global_rect().intersects(help.get_global_rect()), "EN 1280 BossPanel clears HelpLabel")
	await _save_shot("en_03_battle_hud_boss_1280.png")

	# Test Intermission 4-card patch & 3-card port in EN
	gs.set("is_intermission", true)
	gs.set("next_patch_choice_count", 4)
	iu.call(&"open_intermission", 3)
	await _wait_frames(4)
	var cards_row: HBoxContainer = iu.get_node("Overlay/Center/MainVBox/CardsRow") as HBoxContainer
	_assert(cards_row.get_child_count() == 4, "Intermission 4-patch rendered")
	_check_inside_vp(cards_row, vp1280, "Intermission_4Patch_Row_1280")
	await _save_shot("en_04_intermission_4patch_1280.png")

	iu.call(&"_show_port_step")
	await _wait_frames(4)
	_assert(cards_row.get_child_count() == 3, "Intermission 3-port rendered")
	_check_inside_vp(cards_row, vp1280, "Intermission_3Port_Row_1280")
	await _save_shot("en_05_intermission_port_1280.png")

	iu.get_node("Overlay").visible = false
	gs.set("is_intermission", false)

	# PauseMenu -> SettingsOverlay -> Esc closes ONLY SettingsOverlay
	pm.call(&"open_pause")
	await _wait_frames(3)
	_assert(paused, "PauseMenu pauses game")
	_assert(String((pm.get_node("Overlay/Center/Panel/VBox/Title") as Label).text).contains("PAUSED"), "PauseMenu EN title")
	_check_inside_vp(pm.get_node("Overlay/Center/Panel") as Control, vp1280, "PauseMenu_Panel_1280")
	await _save_shot("en_06_pause_1280.png")

	var pm_settings_btn: Button = pm.get_node("Overlay/Center/Panel/VBox/ButtonsRow/SettingsBtn") as Button
	var pm_settings: CanvasLayer = pm.get_node("SettingsOverlay") as CanvasLayer
	pm_settings_btn.pressed.emit()
	await _wait_frames(3)
	_assert(bool(pm_settings.call(&"is_open")), "SettingsOverlay opens from PauseMenu")
	await _save_shot("en_07_settings_pause_1280.png")

	pm._unhandled_input(esc_ev)
	await _wait_frames(3)
	_assert(not bool(pm_settings.call(&"is_open")), "Esc closes SettingsOverlay over PauseMenu")
	_assert(paused and bool(pm.get_node("Overlay").visible), "PauseMenu stays open and paused after closing SettingsOverlay")
	_assert(pm_settings_btn.has_focus(), "PauseMenu SettingsBtn regains focus")
	pm.call(&"close_pause")
	await _wait_frames(2)

	# Victory & GameOver overlays in EN
	bus.game_victory.emit()
	await _wait_frames(4)
	_assert(String((hud.get_node("Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryTitle") as Label).text).contains("COMPILE COMPLETE"), "Victory title EN")
	await _save_shot("en_08_victory_1280.png")
	hud.get_node("Root/VictoryOverlay").visible = false

	bus.player_died.emit()
	await _wait_frames(4)
	_assert(String((hud.get_node("Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverTitle") as Label).text).contains("SIGNAL LOST"), "GameOver title EN")
	await _save_shot("en_09_gameover_1280.png")
	hud.get_node("Root/GameOverOverlay").visible = false

	# Windowed 1920x1080 EN check
	if is_windowed:
		DisplayServer.window_set_size(Vector2i(1920, 1080))
		await _wait_frames(4)
		var vp1920: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
		gs.set("is_game_over", false)
		bus.boss_spawned.emit("CORE AV GATEWAY", 3200.0)
		await _wait_frames(3)
		_check_inside_vp(hud.get_node("Root/BossPanel") as Control, vp1920, "BossPanel_1920")
		_check_inside_vp(hud.get_node("Root/DetonatePanel") as Control, vp1920, "DetonatePanel_1920")
		await _save_shot("en_10_battle_hud_boss_1920.png")

	# Restore original user://settings.cfg state
	if had_cfg:
		var f_write: FileAccess = FileAccess.open(cfg_path, FileAccess.WRITE)
		if f_write != null:
			f_write.store_string(backup_text)
			f_write.close()
	elif FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	sm.call(&"set_master", 100, false, false)
	sm.call(&"set_bgm", 80, false, false)
	sm.call(&"set_sfx", 100, false, false)
	sm.call(&"set_language", "zh", false)

	print("=== SETTINGS & I18N SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
