extends Node2D

var _elapsed: float = 0.0
var _duration: float = 0.32
var _max_radius: float = 90.0
var _color: Color = Color("#FF2E54")
var _chain_count: int = 1
var _mode: StringName = &"explosion"
var _spark_angles: PackedFloat32Array = PackedFloat32Array()
var _spark_lengths: PackedFloat32Array = PackedFloat32Array()
var _p_from: Vector2 = Vector2.ZERO
var _p_to: Vector2 = Vector2.ZERO
var _floating_text: String = ""
var _particles_spawned: bool = false


func _spawn_particles(amount: int, speed_min: float, speed_max: float, lifetime: float, scale_min: float, scale_max: float, color: Color) -> void:
	if _particles_spawned:
		return
	_particles_spawned = true
	var p: CPUParticles2D = CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = amount
	p.lifetime = lifetime
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.damping_min = speed_min * 1.4
	p.damping_max = speed_max * 1.6
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.color = Color(color.r * 1.75, color.g * 1.75, color.b * 1.75, 0.95)
	p.emitting = true
	add_child(p)


func setup(p_radius: float, p_color: Color, p_chain_count: int = 1) -> void:
	_mode = &"explosion"
	_max_radius = p_radius
	_color = p_color
	_chain_count = p_chain_count
	_duration = 0.36
	_elapsed = 0.0
	_spark_angles.clear()
	_spark_lengths.clear()
	var spark_count: int = 10 if p_chain_count < 4 else 14
	for i in range(spark_count):
		var base_angle: float = TAU * float(i) / float(spark_count) + randf_range(-0.22, 0.22)
		_spark_angles.append(base_angle)
		_spark_lengths.append(randf_range(0.65, 1.25))
	_spawn_particles(14 if p_chain_count < 4 else 22, p_radius * 1.4, p_radius * 3.1, 0.34, 3.0, 6.0, p_color)
	queue_redraw()


func setup_shockwave(p_radius: float, p_color: Color) -> void:
	_mode = &"shockwave"
	_max_radius = p_radius
	_color = p_color
	_duration = 0.45
	_elapsed = 0.0
	queue_redraw()


func setup_death_burst(p_color: Color, p_radius: float = 34.0) -> void:
	_mode = &"death"
	_max_radius = p_radius
	_color = p_color
	_duration = 0.28
	_elapsed = 0.0
	_spark_angles.clear()
	_spark_lengths.clear()
	for i in range(8):
		_spark_angles.append(TAU * float(i) / 8.0 + randf_range(-0.25, 0.25))
		_spark_lengths.append(randf_range(0.6, 1.35))
	_spawn_particles(8 if p_radius <= 20.0 else 12, p_radius * 2.2, p_radius * 4.5, 0.26, 2.5, 4.8, p_color)
	queue_redraw()


func setup_boss_phase(p_color: Color) -> void:
	_mode = &"shockwave"
	_max_radius = 290.0
	_color = p_color
	_duration = 0.56
	_elapsed = 0.0
	_spawn_particles(32, 160.0, 480.0, 0.52, 4.0, 8.5, p_color)
	queue_redraw()


func setup_line_pulse(p_from: Vector2, p_to: Vector2, p_color: Color, p_duration: float = 0.16) -> void:
	_mode = &"line"
	_p_from = to_local(p_from)
	_p_to = to_local(p_to)
	_color = p_color
	_duration = p_duration
	_elapsed = 0.0
	queue_redraw()


func setup_floating_text(p_text: String, p_color: Color, p_duration: float = 0.65) -> void:
	_mode = &"text"
	_floating_text = p_text
	_color = p_color
	_duration = p_duration
	_elapsed = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var fade: float = 1.0 - t

	match _mode:
		&"explosion":
			var hdr: Color = Color(_color.r * 1.9, _color.g * 1.9, _color.b * 1.9, fade)
			var inner_flash_alpha: float = maxf(0.0, 1.0 - t * 3.8)
			if inner_flash_alpha > 0.0:
				draw_circle(
					Vector2.ZERO,
					_max_radius * (0.28 + ease_out * 0.42),
					Color(2.2, 2.2, 2.2, inner_flash_alpha * 0.52)
				)
			var fill_alpha: float = fade * 0.18
			draw_circle(Vector2.ZERO, _max_radius * ease_out, Color(_color.r, _color.g, _color.b, fill_alpha))
			draw_arc(Vector2.ZERO, _max_radius * ease_out, 0.0, TAU, 44, hdr, lerpf(6.0, 1.5, t), true)
			draw_arc(
				Vector2.ZERO,
				_max_radius * ease_out * 0.72,
				0.0,
				TAU,
				32,
				Color(2.0, 2.0, 2.0, fade * 0.65),
				lerpf(2.5, 0.6, t),
				true
			)
			for i in range(_spark_angles.size()):
				var ang: float = _spark_angles[i]
				var dir: Vector2 = Vector2.from_angle(ang)
				var r0: float = _max_radius * ease_out * 0.42 * _spark_lengths[i]
				var r1: float = _max_radius * (0.48 + ease_out * 0.68) * _spark_lengths[i]
				draw_line(dir * r0, dir * r1, hdr, lerpf(3.2, 1.0, t), true)
			if _chain_count >= 2:
				var font: Font = ThemeDB.fallback_font
				var label: String = "x%d!" % _chain_count
				var pos: Vector2 = Vector2(-18.0, -28.0 - ease_out * 24.0)
				var fsize: int = 18 + mini(_chain_count, 8)
				draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize, Color(2.1, 2.1, 2.1, fade))

		&"shockwave":
			var r: float = _max_radius * ease_out
			var hdr_s: Color = Color(_color.r * 2.0, _color.g * 2.0, _color.b * 2.0, fade)
			draw_circle(Vector2.ZERO, r, Color(_color.r, _color.g, _color.b, fade * 0.14))
			draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, hdr_s, lerpf(9.0, 1.5, t), true)
			draw_arc(
				Vector2.ZERO,
				r * 0.84,
				0.0,
				TAU,
				48,
				Color(2.2, 2.2, 2.2, fade * 0.75),
				lerpf(3.5, 1.0, t),
				true
			)

		&"death":
			var hdr_d: Color = Color(_color.r * 1.7, _color.g * 1.7, _color.b * 1.7, fade)
			draw_arc(Vector2.ZERO, _max_radius * ease_out, 0.0, TAU, 24, hdr_d, lerpf(3.0, 0.8, t), true)
			for i in range(_spark_angles.size()):
				var dir_d: Vector2 = Vector2.from_angle(_spark_angles[i])
				var p0: Vector2 = dir_d * (_max_radius * ease_out * 0.35 * _spark_lengths[i])
				var p1: Vector2 = dir_d * (_max_radius * ease_out * _spark_lengths[i])
				draw_line(p0, p1, hdr_d, lerpf(2.8, 0.8, t), true)

		&"line":
			var hdr_l: Color = Color(_color.r * 2.0, _color.g * 2.0, _color.b * 2.0, fade)
			draw_line(_p_from, _p_to, hdr_l, lerpf(5.0, 1.0, t), true)
			draw_line(_p_from, _p_to, Color(2.2, 2.2, 2.2, fade * 0.9), lerpf(2.0, 0.5, t), true)

		&"text":
			var font_t: Font = ThemeDB.fallback_font
			var text_pos: Vector2 = Vector2(-24.0, -ease_out * 28.0)
			draw_string(font_t, text_pos, _floating_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color(_color.r * 1.6, _color.g * 1.6, _color.b * 1.6, fade))
