extends Control

const MAIN_SCENE_PATH: String = "res://scenes/main/Main.tscn"
const Scope := preload("res://scenes/ui/Scope.gd")

var _spin: float = 0.0
var _focus_request_id: int = 0

@onready var start_btn: Button = $Center/MainVBox/ButtonsRow/StartBtn
@onready var mute_btn: Button = $Center/MainVBox/ButtonsRow/MuteBtn
@onready var quit_btn: Button = $Center/MainVBox/ButtonsRow/QuitBtn
@onready var diagram_card: Control = $Center/MainVBox/DiagramCard


func _ready() -> void:
	AudioManager.music.menu()
	get_tree().paused = false
	Engine.time_scale = 1.0
	_setup_styles()
	start_btn.pressed.connect(_on_start_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)
	AudioManager.mute_changed.connect(_on_mute_changed)
	_on_mute_changed(AudioManager.is_muted)
	_request_focus(start_btn)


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
	for button: Button in [start_btn, mute_btn, quit_btn]:
		button.add_theme_stylebox_override("normal", normal)
		for state in ["hover", "pressed", "focus", "hover_pressed"]:
			button.add_theme_stylebox_override(state, active)
			button.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
		button.add_theme_color_override("font_color", Scope.WHITE)
		button.mouse_entered.connect(button.grab_focus)


func _on_start_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.reset_run()
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)


func _on_mute_pressed() -> void:
	var muted: bool = AudioManager.toggle_mute()
	if not muted:
		AudioManager.play_sfx(&"ui_click", 1.0, -10.0)


func _on_mute_changed(muted: bool) -> void:
	mute_btn.text = "音效：关" if muted else "音效：开"


func _on_quit_pressed() -> void:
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
	var actions := ["吸收", "进化", "引爆"]
	var hints := ["靠近碎片，满槽编译", "同色再满强化，异色再满融合", "空格 / 右键，沿同色碎片传导"]
	for i in 3:
		var pos := p + Vector2(84, 316 + i * 60)
		draw_string(Scope.FONT, pos, "0%d" % (i + 1), 0, -1, 16, Color(Scope.WHITE, 0.55))
		draw_string(Scope.FONT, pos + Vector2(46, 0), actions[i], 0, -1, 23, Scope.WHITE)
		draw_string(Scope.FONT, pos + Vector2(125, 0), hints[i], 0, -1, 20, Color(Scope.WHITE, 0.8))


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
	# Two fragments per channel carry the pulse back to the core.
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
	var name: String = ["近战消弹", "穿透激光", "病毒传染"][index]
	c.draw_string(Scope.FONT, label + Vector2(-80, 0), "CH-%d   %s" % [index + 1, name],
			HORIZONTAL_ALIGNMENT_CENTER, 160, 17, color)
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
