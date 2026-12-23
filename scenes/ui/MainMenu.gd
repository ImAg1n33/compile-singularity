extends Control

const MAIN_SCENE_PATH: String = "res://scenes/main/Main.tscn"
const Scope := preload("res://scenes/ui/Scope.gd")

var _spin: float = 0.0
var _focus_request_id: int = 0

@onready var code_label: Label = $Center/MainVBox/TitleBox/Code
@onready var title_label: Label = $Center/MainVBox/TitleBox/TitleLabel
@onready var subtitle_label: Label = $Center/MainVBox/TitleBox/SubTitleLabel
@onready var start_btn: Button = $Center/MainVBox/ButtonsRow/StartBtn
@onready var settings_btn: Button = $Center/MainVBox/ButtonsRow/SettingsBtn
@onready var mute_btn_compat: Button = $Center/MainVBox/ButtonsRow/MuteBtn
@onready var quit_btn: Button = $Center/MainVBox/ButtonsRow/QuitBtn
@onready var control_label: Label = $Center/MainVBox/ControlLabel
@onready var diagram_card: Control = $Center/MainVBox/DiagramCard
@onready var settings_overlay: CanvasLayer = $SettingsOverlay


func _ready() -> void:
	AudioManager.music.menu()
	get_tree().paused = false
	Engine.time_scale = 1.0
	_setup_styles()
	start_btn.pressed.connect(_on_start_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)
	settings_overlay.closed.connect(_on_settings_closed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	SettingsManager.language_changed.connect(_on_language_changed)

	if OS.has_feature("web"):
		quit_btn.visible = false

	_on_mute_changed(AudioManager.is_muted)
	_refresh_locale()
	_request_focus(start_btn)


func _exit_tree() -> void:
	_focus_request_id += 1
	if AudioManager.mute_changed.is_connected(_on_mute_changed):
		AudioManager.mute_changed.disconnect(_on_mute_changed)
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


func _process(delta: float) -> void:
	_spin = fmod(_spin + delta, 24.0)
	diagram_card.queue_redraw()


func _setup_styles() -> void:
	diagram_card.draw.connect(_draw_core)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Scope.GLASS
	normal.border_color = Scope.SCALE
	normal.set_border_width_all(1)
	var active := StyleBoxFlat.new()
	active.bg_color = Scope.WHITE
	for button: Button in [start_btn, settings_btn, quit_btn]:
		button.add_theme_stylebox_override("normal", normal)
		for state in ["hover", "pressed", "focus", "hover_pressed"]:
			button.add_theme_stylebox_override(state, active)
			button.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
		button.add_theme_color_override("font_color", Scope.WHITE)
		button.mouse_entered.connect(button.grab_focus)


func _on_language_changed(_locale: String) -> void:
	_refresh_locale()


func _refresh_locale() -> void:
	var is_en: bool = Locale.is_en()
	code_label.text = Locale.t(&"menu_code")
	title_label.text = Locale.t(&"menu_title")
	subtitle_label.text = Locale.t(&"menu_subtitle")
	start_btn.text = Locale.t(&"menu_start")
	settings_btn.text = Locale.t(&"menu_settings")
	quit_btn.text = Locale.t(&"menu_quit")
	control_label.text = Locale.t(&"menu_controls")

	if is_en:
		title_label.add_theme_font_size_override("font_size", 50)
		title_label.add_theme_constant_override("outline_size", 2)
		title_label.add_theme_constant_override("line_spacing", -4)
		title_label.offset_top = 34.0
		subtitle_label.offset_top = 166.0
		subtitle_label.add_theme_font_size_override("font_size", 17)
		control_label.add_theme_font_size_override("font_size", 14)
	else:
		title_label.add_theme_font_size_override("font_size", 98)
		title_label.add_theme_constant_override("outline_size", 4)
		title_label.add_theme_constant_override("line_spacing", 0)
		title_label.offset_top = 23.0
		subtitle_label.offset_top = 155.0
		subtitle_label.add_theme_font_size_override("font_size", 24)
		control_label.add_theme_font_size_override("font_size", 16)

	queue_redraw()
	diagram_card.queue_redraw()


func _on_start_pressed() -> void:
	if bool(settings_overlay.call(&"is_open")):
		return
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.reset_run()
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)


func _on_settings_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	settings_overlay.call(&"open_settings")


func _on_settings_closed() -> void:
	_request_focus(settings_btn)


func _on_mute_changed(muted: bool) -> void:
	# Keep hidden compat MuteBtn synced for automated gate tests (verify_m3.gd).
	mute_btn_compat.text = Locale.t(&"sfx_compat_off" if muted else &"sfx_compat_on")


func _on_quit_pressed() -> void:
	if bool(settings_overlay.call(&"is_open")):
		return
	get_tree().quit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Scope.GLASS)
	Scope.brackets(self, size, Vector2(126, 70))
	var p := (size - Vector2(1280, 720)) / 2
	for y in [252, 490]:
		draw_line(p + Vector2(84, y), p + Vector2(554, y), Scope.SCALE)
		for i in 48:
			var tick := p + Vector2(84 + 10 * i, y)
			draw_line(tick, tick + Vector2.DOWN * (8 if i % 5 == 0 else 3), Scope.SCALE)
	var is_en: bool = Locale.is_en()
	var actions := [
		Locale.t(&"menu_step_1_verb"),
		Locale.t(&"menu_step_2_verb"),
		Locale.t(&"menu_step_3_verb"),
	]
	var hints := [
		Locale.t(&"menu_step_1_desc"),
		Locale.t(&"menu_step_2_desc"),
		Locale.t(&"menu_step_3_desc"),
	]
	for i in 3:
		var pos := p + Vector2(84, 316 + i * 60)
		draw_string(Scope.FONT, pos, "0%d" % (i + 1), 0, -1, 16, Color(Scope.WHITE, 0.55))
		draw_string(Scope.FONT, pos + Vector2(40 if is_en else 46, 0), actions[i], 0, -1, 18 if is_en else 23, Scope.WHITE)
		draw_string(Scope.FONT, pos + Vector2(150 if is_en else 125, 0), hints[i], 0, -1, 15 if is_en else 20, Color(Scope.WHITE, 0.8))


func _draw_core() -> void:
	var c := diagram_card
	var center := c.size / 2
	Scope.polar(c, center, Vector2(278, 278), 52, 5)
	for i in 180:
		var v := Vector2.from_angle(TAU * i / 180.0)
		var major := i % 15 == 0
		c.draw_line(center + v * 262, center + v * (274 if major else 267), Scope.SCALE)
		if major:
			c.draw_string(Scope.FONT, center + v * 289 + Vector2(-20, 4), "%d°" % ((360 - 2 * i) % 360),
					HORIZONTAL_ALIGNMENT_CENTER, 40, 13, Color(Scope.WHITE, 0.6))
	for i in 3:
		_draw_channel(c, center, i)
	Scope.reticle(c, center, 44, Color(Scope.WHITE, 0.6), _spin * PI / 12)
	c.draw_colored_polygon(PackedVector2Array([center + Vector2(24, -18), center + Vector2(-24, -5),
			center + Vector2(-5, 4), center + Vector2(0, 24)]), Scope.WHITE)


func _draw_channel(c: Control, center: Vector2, index: int) -> void:
	var color := Scope.channel(index + 1)
	var v := Vector2.from_angle(deg_to_rad(-90.0 + index * 120))
	var end := center + v * 161.0
	var tangent := v.orthogonal()
	var t := _spin * TAU / 3.0 + index * TAU / 3.0
	var a := center + v * 73 + tangent * 18
	var b := center + v * 113 - tangent * 9
	var path := PackedVector2Array([center + v * 26, a, b, end - v * 23])
	c.draw_polyline(path, Color(color, 0.67), 1.5, true)
	for p: Vector2 in [a, b]:
		c.draw_polyline(PackedVector2Array([p + Vector2.UP * 7, p + Vector2.RIGHT * 7,
				p + Vector2.DOWN * 7, p + Vector2.LEFT * 7, p + Vector2.UP * 7]), color, 2.0, true)
	var f := fposmod(-t * 3 / TAU, 3.0)
	c.draw_circle(path[int(f)].lerp(path[int(f) + 1], f - floorf(f)), 2.8, color)
	var shape := PackedVector2Array()
	var sides := 3 if index == 1 else 4
	for j in sides:
		var angle: float = TAU * j / sides + [PI / 4, -PI / 2, 0.0][index]
		shape.append(end + Vector2.from_angle(angle) * 22)
	c.draw_colored_polygon(shape, Color(color, 0.12))
	shape.append(shape[0])
	c.draw_polyline(shape, color, 2.5, true)
	if index == 2:
		c.draw_line(shape[1], shape[3], color, 1.5)
		c.draw_line(shape[0], shape[2], color, 1.5)
	var label := end + Vector2(0, -53 if index == 0 else 53)
	var ch_keys: Array[StringName] = [&"menu_ch1", &"menu_ch2", &"menu_ch3"]
	c.draw_string(Scope.FONT, label + Vector2(-84, 0), Locale.t(ch_keys[index]),
			HORIZONTAL_ALIGNMENT_CENTER, 168, 17, color)
	var wave := PackedVector2Array()
	for j in 101:
		var phase := t + j * PI / 25
		var y := sin(phase)
		if index == 0:
			y = clampf(y * 12, -1, 1)
		elif index == 2:
			y *= cos(phase * 2)
		wave.append(label + Vector2(j - 50, (-31 if index == 0 else 21) + y * 6))
	c.draw_polyline(wave, Color(color, 0.85), 1.5, true)
