extends Control

const MAIN_SCENE_PATH: String = "res://scenes/main/Main.tscn"

var _grid_scroll: float = 0.0
var _spin: float = 0.0
var _focus_request_id: int = 0

@onready var start_btn: Button = $Center/MainVBox/ButtonsRow/StartBtn
@onready var mute_btn: Button = $Center/MainVBox/ButtonsRow/MuteBtn
@onready var quit_btn: Button = $Center/MainVBox/ButtonsRow/QuitBtn
@onready var diagram_card: PanelContainer = $Center/MainVBox/DiagramCard


func _ready() -> void:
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
	_grid_scroll = fmod(_grid_scroll + delta * 36.0, 60.0)
	_spin += delta * 0.85
	queue_redraw()


func _setup_styles() -> void:
	var card_sb: StyleBoxFlat = StyleBoxFlat.new()
	card_sb.bg_color = Color(0.05, 0.08, 0.14, 0.84)
	card_sb.border_color = Color(0.24, 0.56, 0.88, 0.72)
	card_sb.border_width_left = 2
	card_sb.border_width_right = 2
	card_sb.border_width_top = 2
	card_sb.border_width_bottom = 2
	card_sb.corner_radius_top_left = 8
	card_sb.corner_radius_top_right = 8
	card_sb.corner_radius_bottom_left = 8
	card_sb.corner_radius_bottom_right = 8
	card_sb.content_margin_left = 26
	card_sb.content_margin_right = 26
	card_sb.content_margin_top = 18
	card_sb.content_margin_bottom = 18
	diagram_card.add_theme_stylebox_override("panel", card_sb)

	_style_button(start_btn, Color("#00E5FF"), Color(0.06, 0.16, 0.24, 0.94))
	_style_button(mute_btn, Color("#7BFFB2"), Color(0.06, 0.12, 0.16, 0.92))
	_style_button(quit_btn, Color("#FF2E54"), Color(0.14, 0.06, 0.1, 0.92))


func _style_button(btn: Button, border_col: Color, bg_col: Color) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.border_width_left = 2
	normal.border_width_right = 2
	normal.border_width_top = 2
	normal.border_width_bottom = 2
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_left = 5
	normal.corner_radius_bottom_right = 5
	normal.content_margin_left = 20
	normal.content_margin_right = 20
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10

	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.16)

	var focus_sb: StyleBoxFlat = hover.duplicate() as StyleBoxFlat
	focus_sb.border_color = Color("#FFD166")
	focus_sb.border_width_left = 3
	focus_sb.border_width_right = 3
	focus_sb.border_width_top = 3
	focus_sb.border_width_bottom = 3

	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus_sb)
	btn.add_theme_stylebox_override("pressed", hover)


func _on_start_pressed() -> void:
	AudioManager.play_sfx(&"evolve", 1.1, -4.0)
	get_tree().paused = false
	Engine.time_scale = 1.0
	GameState.reset_run()
	get_tree().change_scene_to_file(MAIN_SCENE_PATH)


func _on_mute_pressed() -> void:
	var muted: bool = AudioManager.toggle_mute()
	if not muted:
		AudioManager.play_sfx(&"pickup", 1.15, -5.0)


func _on_mute_changed(muted: bool) -> void:
	mute_btn.text = "音效：关" if muted else "音效：开"


func _on_quit_pressed() -> void:
	get_tree().quit()


func _draw() -> void:
	var sz: Vector2 = size
	draw_rect(Rect2(Vector2.ZERO, sz), GameState.COLOR_BG, true)

	# 动态赛博暗网格
	var grid_col: Color = GameState.COLOR_GRID
	var x: float = -60.0 + _grid_scroll
	while x < sz.x + 60.0:
		draw_line(Vector2(x, 0.0), Vector2(x, sz.y), grid_col, 1.0)
		x += 60.0
	var y: float = -60.0 + _grid_scroll * 0.5
	while y < sz.y + 60.0:
		draw_line(Vector2(0.0, y), Vector2(sz.x, y), grid_col, 1.0)
		y += 60.0

	# 背景旋转霓虹奇点核心装饰
	var center: Vector2 = sz * 0.5
	var outer_pts: PackedVector2Array = PackedVector2Array()
	for i in range(6):
		var a: float = _spin * 0.45 + TAU * float(i) / 6.0
		outer_pts.append(center + Vector2.from_angle(a) * 235.0)
	outer_pts.append(outer_pts[0])
	draw_polyline(outer_pts, Color(0.0, 0.9, 1.0, 0.14), 2.0, true)

	var inner_pts: PackedVector2Array = PackedVector2Array()
	for i in range(4):
		var a2: float = -_spin * 0.8 + TAU * float(i) / 4.0
		inner_pts.append(center + Vector2.from_angle(a2) * 165.0)
	inner_pts.append(inner_pts[0])
	draw_polyline(inner_pts, Color(1.0, 0.18, 0.33, 0.13), 2.0, true)

	draw_arc(center, 275.0, 0.0, TAU, 64, Color(0.72, 0.2, 1.0, 0.1), 1.5, true)
