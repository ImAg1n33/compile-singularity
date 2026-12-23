extends CanvasLayer

const Scope := preload("res://scenes/ui/Scope.gd")

var _is_open: bool = false
var _focus_request_id: int = 0

@onready var overlay: ColorRect = $Overlay
@onready var panel: PanelContainer = $Overlay/Center/Panel
@onready var title_label: Label = $Overlay/Center/Panel/VBox/Title
@onready var form_label: Label = $Overlay/Center/Panel/VBox/FormLabel
@onready var form_desc_label: Label = $Overlay/Center/Panel/VBox/FormDescLabel
@onready var state_label: Label = $Overlay/Center/Panel/VBox/StateLabel
@onready var patches_label: Label = $Overlay/Center/Panel/VBox/PatchesLabel
@onready var resume_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/ResumeBtn
@onready var settings_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/SettingsBtn
@onready var restart_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/RestartBtn
@onready var menu_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/MenuBtn
@onready var settings_overlay: CanvasLayer = $SettingsOverlay


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.visible = false
	_setup_styles()
	resume_btn.pressed.connect(close_pause)
	resume_btn.pressed.connect(AudioManager.play_sfx.bind(&"ui_click", 1.0, -10.0))
	settings_btn.pressed.connect(_on_settings_pressed)
	restart_btn.pressed.connect(_on_restart_pressed)
	menu_btn.pressed.connect(_on_menu_pressed)
	settings_overlay.closed.connect(_on_settings_closed)
	SettingsManager.language_changed.connect(_on_language_changed)
	_refresh_locale()


func _exit_tree() -> void:
	_focus_request_id += 1
	if SettingsManager.language_changed.is_connected(_on_language_changed):
		SettingsManager.language_changed.disconnect(_on_language_changed)


func _request_focus(btn: Button) -> void:
	_focus_request_id += 1
	var req_id: int = _focus_request_id
	call_deferred(&"_apply_focus_if_current", req_id, btn)


func _apply_focus_if_current(req_id: int, btn: Button) -> void:
	if req_id != _focus_request_id:
		return
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_instance_valid(btn) or not btn.is_inside_tree() or btn.is_queued_for_deletion():
		return
	if not btn.is_visible_in_tree() or btn.disabled or btn.focus_mode == Control.FOCUS_NONE:
		return
	btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if bool(settings_overlay.call(&"is_open")):
		if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
			AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
			settings_overlay.call(&"close_settings")
			var vp_s: Viewport = get_viewport()
			if vp_s != null:
				vp_s.set_input_as_handled()
		return
	if event.is_action_pressed("debug_restart"):
		if _is_open:
			var vp_r: Viewport = get_viewport()
			_on_restart_pressed()
			if vp_r != null:
				vp_r.set_input_as_handled()
		return
	if event.is_action_pressed("pause_game"):
		if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
			return
		if _is_open:
			close_pause()
		else:
			open_pause()
		get_viewport().set_input_as_handled()


func _setup_styles() -> void:
	overlay.draw.connect(_draw_scope_frame)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Scope.GLASS
	sb.border_color = Scope.SCALE
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 1
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)

	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Scope.GLASS
	normal.border_color = Scope.SCALE
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 1
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = Scope.WHITE
	for btn: Button in [resume_btn, settings_btn, restart_btn, menu_btn]:
		btn.focus_mode = Control.FOCUS_ALL
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_color_override("font_color", Scope.WHITE)
		for state in ["hover", "pressed", "focus", "hover_pressed"]:
			btn.add_theme_stylebox_override(state, active)
			btn.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
		btn.mouse_entered.connect(btn.grab_focus)


func _draw_scope_frame() -> void:
	Scope.brackets(overlay, overlay.size, Vector2(126, 70))


func open_pause() -> void:
	if _is_open:
		return
	_is_open = true
	_refresh_locale()
	overlay.visible = true
	get_tree().paused = true
	_request_focus(resume_btn)


func close_pause() -> void:
	if bool(settings_overlay.call(&"is_open")):
		settings_overlay.call(&"close_settings")
	_focus_request_id += 1
	_is_open = false
	overlay.visible = false
	get_tree().paused = false


func _on_language_changed(_locale: String) -> void:
	_refresh_locale()


func _refresh_locale() -> void:
	title_label.text = Locale.t(&"pause_title")
	resume_btn.text = Locale.t(&"pause_resume")
	settings_btn.text = Locale.t(&"pause_settings")
	restart_btn.text = Locale.t(&"pause_restart")
	menu_btn.text = Locale.t(&"pause_menu")
	_refresh_info()


func _refresh_info() -> void:
	var form: EvolutionFormData = GameState.current_form
	if form != null:
		form_label.text = Locale.t(&"pause_form_prefix") + Locale.tf(&"hud_tier_fmt", [form.tier, Locale.form_name(form)])
		form_label.add_theme_color_override("font_color", Scope.trace_color(form.core_color))
		form_desc_label.text = GameState.get_form_description(form.form_id)
	else:
		form_label.text = Locale.t(&"pause_form_prefix") + Locale.tf(&"hud_tier_fmt", [0, Locale.form_name_by_id(&"blank")])
		form_label.add_theme_color_override("font_color", Scope.WHITE)
		form_desc_label.text = GameState.get_form_description(&"blank")

	var player: Node = get_tree().get_first_node_in_group(&"player")
	var hp_txt: String = "--"
	var shield_txt: String = "0"
	if player != null and is_instance_valid(player):
		hp_txt = "%d/%d" % [int(ceilf(float(player.get("hp")))), int(roundf(float(player.get("max_hp"))))]
		shield_txt = "%d" % int(roundf(float(player.get("overload_shield"))))

	var overload_txt: String = Locale.t(&"pause_overload_locked")
	if GameState.current_tier >= 2:
		overload_txt = "%d / %d" % [GameState.overload_progress, GameState.get_overload_threshold()]
	state_label.text = Locale.tf(&"pause_hp_shield", [
		hp_txt, shield_txt, overload_txt, GameState.max_chain_count
	])

	var lines: Array[String] = GameState.get_patches_summary_lines()
	if lines.is_empty():
		patches_label.text = Locale.t(&"pause_patches_none")
	else:
		patches_label.text = Locale.t(&"pause_patches_header") + "\n".join(lines)


func _on_settings_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	settings_overlay.call(&"open_settings")


func _on_settings_closed() -> void:
	if _is_open:
		_request_focus(settings_btn)


func _on_restart_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	if bool(settings_overlay.call(&"is_open")):
		settings_overlay.call(&"close_settings")
	_is_open = false
	overlay.visible = false
	var main_node: Node = get_parent()
	if main_node != null and main_node.has_method(&"restart_run"):
		main_node.call(&"restart_run")
	else:
		get_tree().paused = false
		Engine.time_scale = 1.0
		GameState.reset_run()
		get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func _on_menu_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	if bool(settings_overlay.call(&"is_open")):
		settings_overlay.call(&"close_settings")
	_is_open = false
	overlay.visible = false
	var main_node: Node = get_parent()
	if main_node != null and main_node.has_method(&"return_to_main_menu"):
		main_node.call(&"return_to_main_menu")
	else:
		get_tree().paused = false
		Engine.time_scale = 1.0
		GameState.reset_run()
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
