extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

const BEAM_HALF_LENGTH: float = 1800.0
const BEAM_HIT_HALF_WIDTH: float = 24.0

var angles: Array[float] = []
var warn_time: float = 1.0
var burn_time: float = 0.45
var damage: float = 16.0
var is_burning: bool = false

var _elapsed: float = 0.0
var _player_ref: Node2D = null
var _did_burn_sfx: bool = false


func _ready() -> void:
	# 故意不加入 enemy_bullets 组：扫描激光不可被红系劈斩或 280px 奇点震波清除
	add_to_group(&"boss_hazards")
	z_index = 12
	_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	queue_redraw()


func setup(p_angles: Array[float], p_warn_time: float = 1.0, p_burn_time: float = 0.45, p_damage: float = 16.0) -> void:
	angles = p_angles.duplicate()
	warn_time = maxf(p_warn_time, 0.1)
	burn_time = maxf(p_burn_time, 0.1)
	damage = p_damage
	is_burning = false
	_elapsed = 0.0
	_did_burn_sfx = false
	AudioManager.play_sfx(&"boss_laser_warn", 1.0, -3.5)
	queue_redraw()


func _process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_victory or GameState.is_intermission:
		queue_free()
		return

	_elapsed += delta
	if not is_burning and _elapsed >= warn_time:
		is_burning = true
		if not _did_burn_sfx:
			_did_burn_sfx = true
			AudioManager.play_sfx(&"boss_laser_fire", 1.0, -3.5)
			SignalBus.camera_shake_requested.emit(6.5)

	if is_burning:
		_check_player_hit()
		if _elapsed >= warn_time + burn_time:
			queue_free()
			return

	queue_redraw()


func _check_player_hit() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	if _player_ref == null or not _player_ref.has_method(&"take_damage"):
		return

	var rel: Vector2 = _player_ref.global_position - global_position
	for ang in angles:
		var dir: Vector2 = Vector2.from_angle(ang)
		var proj: float = rel.dot(dir)
		if absf(proj) > BEAM_HALF_LENGTH:
			continue
		var perp: float = absf(rel.cross(dir))
		if perp <= BEAM_HIT_HALF_WIDTH:
			_player_ref.call(&"take_damage", damage)
			return


func _draw() -> void:
	if angles.is_empty():
		return

	if not is_burning:
		var frac: float = clampf(_elapsed / maxf(warn_time, 0.001), 0.0, 1.0)
		var pulse_freq: float = lerpf(16.0, 54.0, frac * frac)
		var blink: float = 0.5 + 0.5 * sin(_elapsed * pulse_freq)
		var rail_col: Color = Color("#FF5A36", lerpf(0.35, 0.92, frac * 0.7 + blink * 0.3))
		var axis_col: Color = Color("#FFF4D6", 0.92) if (frac > 0.65 and blink > 0.55) else Color(Scope.RED, lerpf(0.55, 1.0, frac * 0.65 + blink * 0.35))
		var rail_w: float = lerpf(1.6, 3.0, frac)
		var axis_w: float = lerpf(2.8, 5.0, frac)
		var rail_offset: float = BEAM_HIT_HALF_WIDTH * 0.68
		var dash_len: float = 26.0
		var gap_len: float = 14.0
		var step: float = dash_len + gap_len
		for ang in angles:
			var dir: Vector2 = Vector2.from_angle(ang)
			var perp: Vector2 = dir.orthogonal()
			var d: float = -BEAM_HALF_LENGTH
			while d < BEAM_HALF_LENGTH:
				var d_end: float = minf(d + dash_len, BEAM_HALF_LENGTH)
				draw_line(dir * d, dir * d_end, axis_col, axis_w, true)
				draw_line(dir * d + perp * rail_offset, dir * d_end + perp * rail_offset, rail_col, rail_w, true)
				draw_line(dir * d - perp * rail_offset, dir * d_end - perp * rail_offset, rail_col, rail_w, true)
				d += step
		var ret_r: float = lerpf(40.0, 16.0, frac)
		Scope.reticle(self, Vector2.ZERO, ret_r, axis_col, _elapsed * 3.0)
		draw_circle(Vector2.ZERO, lerpf(10.0, 22.0, frac), Color("#FF5A36", 0.22 + 0.30 * blink))
		draw_circle(Vector2.ZERO, lerpf(4.0, 9.0, frac), Color("#FFF4D6", 0.35 + 0.55 * blink))
	else:
		var burn_t: float = clampf((_elapsed - warn_time) / maxf(burn_time, 0.001), 0.0, 1.0)
		var fade: float = 1.0 - pow(burn_t, 2.2)
		var outer_w: float = BEAM_HIT_HALF_WIDTH * 2.0
		var mid_w: float = lerpf(14.0, 7.0, burn_t)
		var core_w: float = lerpf(4.0, 2.0, burn_t)
		var outer_col: Color = Color(Scope.RED, 0.10 * fade)
		var mid_col: Color = Color(Scope.RED, 0.53 * fade)
		var core_col: Color = Color(Scope.AMBER, 0.72 * fade)
		for ang in angles:
			var dir: Vector2 = Vector2.from_angle(ang)
			var p0: Vector2 = -dir * BEAM_HALF_LENGTH
			var p1: Vector2 = dir * BEAM_HALF_LENGTH
			draw_line(p0, p1, outer_col, outer_w, true)
			draw_line(p0, p1, mid_col, mid_w, true)
			draw_line(p0, p1, core_col, core_w, true)
		draw_circle(Vector2.ZERO, lerpf(58.0, 26.0, burn_t), Color(Scope.AMBER, 0.12 * fade))
