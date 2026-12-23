extends HBoxContainer

const Scope := preload("res://scenes/ui/Scope.gd")

var _toggle := Button.new()
var _level := HSlider.new()
var _readout := Label.new()
var _music := AudioManager.music


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_toggle.custom_minimum_size = Vector2(100, 34)
	_toggle.add_theme_font_size_override("font_size", 16)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Scope.GLASS
	normal.border_color = Scope.SCALE
	normal.set_border_width_all(1)
	var active := StyleBoxFlat.new()
	active.bg_color = Scope.WHITE
	_toggle.add_theme_stylebox_override("normal", normal)
	_toggle.add_theme_color_override("font_color", Scope.WHITE)
	for state in ["hover", "pressed", "focus"]:
		_toggle.add_theme_stylebox_override(state, active)
		_toggle.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
	_toggle.pressed.connect(_toggle_mute)
	add_child(_toggle)

	_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level.size_flags_vertical = Control.SIZE_FILL
	_level.step = 5.0
	_level.max_value = 100.0
	for part in ["slider", "grabber_area", "grabber_area_highlight", "focus"]:
		_level.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]:
		_level.add_theme_icon_override(icon, PlaceholderTexture2D.new())
	_level.draw.connect(_draw_scale)
	_level.value_changed.connect(_on_level)
	_level.drag_ended.connect(_end_drag)
	add_child(_level)
	_readout.custom_minimum_size.x = 55
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_readout.add_theme_font_size_override("font_size", 17)
	add_child(_readout)
	_music.settings_changed.connect(_update)
	_update()


func _exit_tree() -> void:
	if is_instance_valid(_music) and _music.settings_changed.is_connected(_update):
		_music.settings_changed.disconnect(_update)


func _end_drag(changed: bool) -> void:
	if changed:
		_music.save_settings()


func _on_level(value: float) -> void:
	_music.configure(roundi(value), false)
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_music.save_settings()


func _toggle_mute() -> void:
	if _music.volume == 0:
		_music.configure(80, false)
	else:
		_music.configure(_music.volume, not _music.muted)
	_music.save_settings()
	AudioManager.play_sfx(&"ui_click")


func _update() -> void:
	var off := _music.muted or _music.volume == 0
	_toggle.text = "BGM  关" if off else "BGM  开"
	_readout.text = "%d%%" % _music.volume
	_readout.add_theme_color_override("font_color", Scope.AMBER if off else Scope.WHITE)
	_level.set_value_no_signal(_music.volume)
	_level.queue_redraw()


func _draw_scale() -> void:
	var step := _level.size.x / 20.0
	var mid := floorf(_level.size.y * 0.5)
	var ink := Scope.SCALE if (_music.muted or _music.volume == 0) else Scope.CYAN
	for i in 20:
		var x := roundf(step * i)
		_level.draw_rect(Rect2(x, mid - 5, floorf(step) - 2, 10), ink if i * 5 < _level.value else Scope.GRID)
		if i % 5 == 0:
			_level.draw_line(Vector2(x, mid - 12), Vector2(x, mid - 8), Scope.SCALE)
	if _level.has_focus() or Rect2(Vector2.ZERO, _level.size).has_point(_level.get_local_mouse_position()):
		_level.draw_line(Vector2(0, mid + 10), Vector2(_level.size.x, mid + 10), Scope.WHITE)
