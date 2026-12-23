extends Node2D

# Draw two previous poses in the current camera space. No per-frame nodes or tweens.
@onready var line := get_parent() as Line2D
var previous: Transform2D
var older: Transform2D
var stroke: PackedVector2Array
var has_trail := false


func _ready() -> void:
	show_behind_parent = true
	previous = global_transform
	older = previous
	stroke = line.points
	if line.closed and not stroke.is_empty():
		stroke.append(stroke[0])
	set_process(DisplayServer.get_name() != "headless")


func sync_stroke() -> void:
	if line == null:
		return
	stroke = line.points
	if line.closed and not stroke.is_empty():
		stroke.append(stroke[0])


func _process(_delta: float) -> void:
	if not has_trail and global_transform == previous and previous == older:
		return
	queue_redraw()


func _draw() -> void:
	has_trail = false
	var pose := global_transform
	if not is_zero_approx(pose.determinant()) and pose.origin.distance_to(previous.origin) < 48.0:
		var inverse := pose.affine_inverse()
		if pose != older and pose.origin.distance_to(older.origin) < 64:
			has_trail = true
			draw_set_transform_matrix(inverse * older)
			draw_polyline(stroke, Color(line.default_color, 0.022), line.width, true)
		if pose != previous:
			has_trail = true
			draw_set_transform_matrix(inverse * previous)
			draw_polyline(stroke, Color(line.default_color, 0.055), line.width, true)
	older = previous
	previous = pose
