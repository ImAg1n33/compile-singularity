extends CanvasLayer

signal closed()

const Scope := preload("res://scenes/ui/Scope.gd")

var _is_open: bool = false
var _focus_request_id: int = 0
var _rows: Dictionary = {}

@onready var overlay: ColorRect = $Overlay
@onready var panel: PanelContainer = $Overlay/Center/Panel
@onready var title_label: Label = $Overlay/Center/Panel/VBox/HeaderRow/TitleLabel
@onready var esc_hint_label: Label = $Overlay/Center/Panel/VBox/HeaderRow/EscHintLabel
@onready var audio_header: Label = $Overlay/Center/Panel/VBox/AudioHeader
@onready var master_row: HBoxContainer = $Overlay/Center/Panel/VBox/MasterRow
@onready var bgm_row: HBoxContainer = $Overlay/Center/Panel/VBox/BgmRow
@onready var sfx_row: HBoxContainer = $Overlay/Center/Panel/VBox/SfxRow
@onready var lang_header: Label = $Overlay/Center/Panel/VBox/LangHeader
@onready var lang_zh_btn: Button = $Overlay/Center/Panel/VBox/LangRow/LangZhBtn
@onready var lang_en_btn: Button = $Overlay/Center/Panel/VBox/LangRow/LangEnBtn
@onready var close_btn: Button = $Overlay/Center/Panel/VBox/FooterRow/CloseBtn


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.visible = false
	_setup_panel_style()
	_build_audio_row(&"master", master_row, &"settings_master")
	_build_audio_row(&"bgm", bgm_row, &"settings_bgm")
	_build_audio_row(&"sfx", sfx_row, &"settings_sfx")
	_style_standard_button(close_btn, Scope.SCALE)

	lang_zh_btn.pressed.connect(func() -> void: _on_select_language("zh"))
	lang_en_btn.pressed.connect(func() -> void: _on_select_language("en"))
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
		close_settings()
	)

	SettingsManager.audio_settings_changed.connect(_refresh_audio)
	SettingsManager.language_changed.connect(_on_language_changed)
	_refresh_locale()
	_refresh_audio()


func _exit_tree() -> void:
	_focus_request_id += 1
	if SettingsManager.audio_settings_changed.is_connected(_refresh_audio):
		SettingsManager.audio_settings_changed.disconnect(_refresh_audio)
	if SettingsManager.language_changed.is_connected(_on_language_changed):
		SettingsManager.language_changed.disconnect(_on_language_changed)


func is_open() -> bool:
	return _is_open


func open_settings() -> void:
	if _is_open:
		return
	_is_open = true
	_refresh_locale()
	_refresh_audio()
	overlay.visible = true
	_request_focus(close_btn)


func close_settings() -> void:
	if not _is_open:
		return
	_focus_request_id += 1
	_is_open = false
	overlay.visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
		close_settings()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _setup_panel_style() -> void:
	overlay.draw.connect(_draw_scope_frame)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Scope.GLASS
	sb.border_color = Scope.SCALE
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 1
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)


func _draw_scope_frame() -> void:
	Scope.brackets(overlay, overlay.size, Vector2(126, 70))


func _style_standard_button(btn: Button, border_col: Color) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Scope.GLASS
	normal.border_color = border_col
	normal.set_border_width_all(1)
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = Scope.WHITE
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_color_override("font_color", Scope.WHITE)
	for state in ["hover", "pressed", "focus", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, active)
		btn.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
	if not btn.mouse_entered.is_connected(btn.grab_focus):
		btn.mouse_entered.connect(btn.grab_focus)


func _style_lang_button(btn: Button, selected: bool) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Scope.CYAN if selected else Scope.GLASS
	normal.border_color = Scope.CYAN if selected else Scope.SCALE
	normal.set_border_width_all(1)
	var active: StyleBoxFlat = StyleBoxFlat.new()
	active.bg_color = Scope.WHITE
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_color_override("font_color", Scope.GLASS if selected else Scope.WHITE)
	for state in ["hover", "pressed", "focus", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, active)
		btn.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
	if not btn.mouse_entered.is_connected(btn.grab_focus):
		btn.mouse_entered.connect(btn.grab_focus)


func _build_audio_row(channel_id: StringName, container: HBoxContainer, label_key: StringName) -> void:
	var name_lbl: Label = Label.new()
	name_lbl.custom_minimum_size = Vector2(108, 32)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", Scope.WHITE)
	container.add_child(name_lbl)

	var toggle: Button = Button.new()
	toggle.name = "%sToggleBtn" % String(channel_id).capitalize()
	toggle.custom_minimum_size = Vector2(76, 32)
	toggle.add_theme_font_size_override("font_size", 14)
	_style_standard_button(toggle, Scope.SCALE)
	toggle.pressed.connect(func() -> void: _on_toggle_channel(channel_id))
	container.add_child(toggle)

	var slider: HSlider = HSlider.new()
	slider.name = "%sSlider" % String(channel_id).capitalize()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_FILL
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.focus_mode = Control.FOCUS_ALL
	for part in ["slider", "grabber_area", "grabber_area_highlight", "focus"]:
		slider.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(icon, PlaceholderTexture2D.new())
	slider.draw.connect(_draw_led_scale.bind(slider, channel_id))
	slider.value_changed.connect(func(v: float) -> void: _on_slider_changed(channel_id, v))
	slider.drag_ended.connect(func(changed: bool) -> void: _on_slider_drag_ended(channel_id, changed))
	container.add_child(slider)

	var readout: Label = Label.new()
	readout.custom_minimum_size = Vector2(56, 32)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.add_theme_font_size_override("font_size", 16)
	container.add_child(readout)

	_rows[channel_id] = {
		"label_key": label_key,
		"label": name_lbl,
		"toggle": toggle,
		"slider": slider,
		"readout": readout,
	}


func _get_channel_state(channel_id: StringName) -> Dictionary:
	match channel_id:
		&"master":
			return {"vol": SettingsManager.master_volume, "muted": SettingsManager.master_muted}
		&"bgm":
			return {"vol": SettingsManager.bgm_volume, "muted": SettingsManager.bgm_muted}
		_:
			return {"vol": SettingsManager.sfx_volume, "muted": SettingsManager.sfx_muted}


func _apply_channel_state(channel_id: StringName, vol: int, muted: bool, persist: bool) -> void:
	match channel_id:
		&"master":
			SettingsManager.set_master(vol, muted, persist)
		&"bgm":
			SettingsManager.set_bgm(vol, muted, persist)
		_:
			SettingsManager.set_sfx(vol, muted, persist)


func _on_toggle_channel(channel_id: StringName) -> void:
	var st: Dictionary = _get_channel_state(channel_id)
	var cur_vol: int = int(st["vol"])
	var cur_muted: bool = bool(st["muted"])
	var next_vol: int = cur_vol
	var next_muted: bool = not cur_muted
	if cur_vol == 0:
		next_vol = 80 if channel_id == &"bgm" else 100
		next_muted = false
	_apply_channel_state(channel_id, next_vol, next_muted, true)
	if not next_muted:
		AudioManager.play_sfx(&"ui_click", 1.0, -10.0)


func _on_slider_changed(channel_id: StringName, value: float) -> void:
	var persist_now: bool = not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_apply_channel_state(channel_id, roundi(value), false, persist_now)


func _on_slider_drag_ended(channel_id: StringName, changed: bool) -> void:
	if changed:
		SettingsManager.save_settings()
		if channel_id == &"sfx" or channel_id == &"master":
			AudioManager.play_sfx(&"ui_click", 1.0, -10.0)


func _on_select_language(locale: String) -> void:
	SettingsManager.set_language(locale, true)
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)


func _on_language_changed(_locale: String) -> void:
	_refresh_locale()
	_refresh_audio()


func _refresh_locale() -> void:
	title_label.text = Locale.t(&"settings_title")
	esc_hint_label.text = Locale.t(&"settings_esc_hint")
	audio_header.text = Locale.t(&"settings_audio_header")
	lang_header.text = Locale.t(&"settings_lang_header")
	close_btn.text = Locale.t(&"settings_close")
	for cid in _rows.keys():
		var row: Dictionary = _rows[cid]
		var lbl: Label = row["label"] as Label
		lbl.text = Locale.t(row["label_key"])
	var is_en: bool = Locale.is_en()
	_style_lang_button(lang_zh_btn, not is_en)
	_style_lang_button(lang_en_btn, is_en)


func _refresh_audio() -> void:
	for cid in _rows.keys():
		var row: Dictionary = _rows[cid]
		var st: Dictionary = _get_channel_state(cid)
		var vol: int = int(st["vol"])
		var off: bool = bool(st["muted"]) or vol == 0
		var toggle: Button = row["toggle"] as Button
		var slider: HSlider = row["slider"] as HSlider
		var readout: Label = row["readout"] as Label
		toggle.text = Locale.t(&"settings_off" if off else &"settings_on")
		toggle.add_theme_color_override("font_color", Scope.AMBER if off else Scope.WHITE)
		readout.text = "%d%%" % vol
		readout.add_theme_color_override("font_color", Scope.AMBER if off else Scope.WHITE)
		slider.set_value_no_signal(float(vol))
		slider.queue_redraw()


func _draw_led_scale(slider: HSlider, channel_id: StringName) -> void:
	var st: Dictionary = _get_channel_state(channel_id)
	var off: bool = bool(st["muted"]) or int(st["vol"]) == 0
	var count: int = 20
	var step: float = slider.size.x / float(count)
	var mid: float = floorf(slider.size.y * 0.5)
	var ink: Color = Scope.SCALE if off else Scope.CYAN
	for i in range(count):
		var x: float = roundf(step * float(i))
		var seg_w: float = maxf(floorf(step) - 2.0, 2.0)
		var lit: bool = float(i * 5) < slider.value
		slider.draw_rect(Rect2(x, mid - 5.0, seg_w, 10.0), ink if lit else Scope.GRID)
		if i % 5 == 0:
			slider.draw_line(Vector2(x, mid - 12.0), Vector2(x, mid - 8.0), Scope.SCALE)
	if slider.has_focus() or Rect2(Vector2.ZERO, slider.size).has_point(slider.get_local_mouse_position()):
		slider.draw_line(Vector2(0.0, mid + 10.0), Vector2(slider.size.x, mid + 10.0), Scope.WHITE)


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
