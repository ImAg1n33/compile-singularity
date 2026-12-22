extends CanvasLayer

var _is_open: bool = false
var _focus_request_id: int = 0

@onready var overlay: ColorRect = $Overlay
@onready var panel: PanelContainer = $Overlay/Center/Panel
@onready var form_label: Label = $Overlay/Center/Panel/VBox/FormLabel
@onready var form_desc_label: Label = $Overlay/Center/Panel/VBox/FormDescLabel
@onready var state_label: Label = $Overlay/Center/Panel/VBox/StateLabel
@onready var patches_label: Label = $Overlay/Center/Panel/VBox/PatchesLabel
@onready var resume_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/ResumeBtn
@onready var mute_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/MuteBtn
@onready var restart_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/RestartBtn
@onready var menu_btn: Button = $Overlay/Center/Panel/VBox/ButtonsRow/MenuBtn


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.visible = false
	_setup_styles()
	resume_btn.pressed.connect(close_pause)
	resume_btn.pressed.connect(AudioManager.play_sfx.bind(&"ui_click", 1.0, -10.0))
	mute_btn.pressed.connect(_on_mute_pressed)
	restart_btn.pressed.connect(_on_restart_pressed)
	menu_btn.pressed.connect(_on_menu_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	_on_mute_changed(AudioManager.is_muted)


func _exit_tree() -> void:
	_focus_request_id += 1
	if AudioManager.mute_changed.is_connected(_on_mute_changed):
		AudioManager.mute_changed.disconnect(_on_mute_changed)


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
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.15, 0.95)
	sb.border_color = Color("#00E5FF")
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 4
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", sb)
	for btn in [resume_btn, mute_btn, restart_btn, menu_btn]:
		var b_sb: StyleBoxFlat = StyleBoxFlat.new()
		b_sb.bg_color = Color(0.08, 0.13, 0.22, 0.94)
		b_sb.border_color = Color(0.28, 0.65, 0.92, 0.68)
		b_sb.border_width_left = 1
		b_sb.border_width_right = 1
		b_sb.border_width_top = 1
		b_sb.border_width_bottom = 1
		b_sb.corner_radius_top_left = 4
		b_sb.corner_radius_top_right = 4
		b_sb.corner_radius_bottom_left = 4
		b_sb.corner_radius_bottom_right = 4
		var b_focus: StyleBoxFlat = b_sb.duplicate() as StyleBoxFlat
		b_focus.border_color = Color("#FFD166")
		b_focus.border_width_left = 3
		b_focus.border_width_right = 3
		b_focus.border_width_top = 3
		b_focus.border_width_bottom = 3
		b_focus.bg_color = Color(0.14, 0.24, 0.38, 0.98)
		btn.focus_mode = Control.FOCUS_ALL
		btn.add_theme_stylebox_override("normal", b_sb)
		btn.add_theme_stylebox_override("hover", b_focus)
		btn.add_theme_stylebox_override("focus", b_focus)


func open_pause() -> void:
	if _is_open:
		return
	_is_open = true
	_refresh_info()
	overlay.visible = true
	get_tree().paused = true
	_request_focus(resume_btn)


func close_pause() -> void:
	_focus_request_id += 1
	_is_open = false
	overlay.visible = false
	get_tree().paused = false


func _refresh_info() -> void:
	var form: EvolutionFormData = GameState.current_form
	if form != null:
		form_label.text = "当前形态：[%d阶] %s" % [form.tier, form.display_name]
		form_label.add_theme_color_override("font_color", form.core_color)
		form_desc_label.text = GameState.get_form_description(form.form_id)
	else:
		form_label.text = "当前形态：[0阶] 空白核心"
		form_desc_label.text = GameState.get_form_description(&"blank")

	var player: Node = get_tree().get_first_node_in_group(&"player")
	var hp_txt: String = "--"
	var shield_txt: String = "0"
	if player != null and is_instance_valid(player):
		hp_txt = "%d/%d" % [int(ceilf(float(player.get("hp")))), int(roundf(float(player.get("max_hp"))))]
		shield_txt = "%d" % int(roundf(float(player.get("overload_shield"))))

	var overload_txt: String = "未解锁（二阶开启）"
	if GameState.current_tier >= 2:
		overload_txt = "%d / %d" % [GameState.overload_progress, GameState.get_overload_threshold()]
	state_label.text = "HP: %s   |   过载护盾: %s   |   奇点进度: %s   |   最高连锁: %d" % [
		hp_txt, shield_txt, overload_txt, GameState.max_chain_count
	]

	var lines: Array[String] = GameState.get_patches_summary_lines()
	if lines.is_empty():
		patches_label.text = "已安装补丁：无"
	else:
		patches_label.text = "已安装补丁：\n" + "\n".join(lines)


func _on_mute_pressed() -> void:
	var muted: bool = AudioManager.toggle_mute()
	if not muted:
		AudioManager.play_sfx(&"ui_click", 1.0, -10.0)


func _on_mute_changed(muted: bool) -> void:
	mute_btn.text = "音效：关" if muted else "音效：开"


func _on_restart_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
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
