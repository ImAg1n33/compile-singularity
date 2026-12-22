extends Line2D

# Visual history in player-local coordinates. Never feeds back into movement.
const Scope := preload("res://scenes/ui/Scope.gd")
const SEGMENTS := 12

var ring_offset := Vector2.ZERO
var _spring_velocity := Vector2.ZERO
var _previous := Vector2.ZERO
var _path := PackedVector2Array()


func _ready() -> void:
	_previous = global_position
	_path.resize(SEGMENTS + 1)
	z_index = -1
	antialiased = true
	width = 4.5
	width_curve = Curve.new()
	width_curve.add_point(Vector2(0, 1))
	width_curve.add_point(Vector2(1, 0))
	gradient = Gradient.new()
	gradient.colors = PackedColorArray([Color(Scope.WHITE, 0.64), Color(Scope.WHITE, 0.0)])


func _physics_process(delta: float) -> void:
	var displacement := global_position - _previous
	_previous = global_position
	if displacement.length_squared() > 64.0 * 64.0:
		_path.fill(Vector2.ZERO)
		_spring_velocity = Vector2.ZERO
		ring_offset = Vector2.ZERO
		clear_points()
		return

	# Each segment follows the preceding one, including while retracting.
	var step := clampf(delta, 0, 1.0 / 30.0)
	var follow := 1.0 - exp(-32.0 * step)
	for i in range(1, SEGMENTS + 1):
		_path[i] = (_path[i] - displacement).lerp(_path[i - 1], follow)
	if _path[SEGMENTS].length_squared() > 0.25:
		points = _path
	elif get_point_count() > 0:
		clear_points()

	var target := (-displacement / maxf(delta, 0.001) * 0.012).limit_length(3.5)
	_spring_velocity += ((target - ring_offset) * 900.0 - _spring_velocity * 42.0) * step
	ring_offset = (ring_offset + _spring_velocity * step).limit_length(4.0)
