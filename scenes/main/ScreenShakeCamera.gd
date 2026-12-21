extends Camera2D

@export var target_path: NodePath
@export var follow_smooth: float = 10.0
@export var shake_decay: float = 28.0

var _target: Node2D = null
var _shake_intensity: float = 0.0


func _ready() -> void:
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node2D
	if _target == null:
		_target = get_tree().get_first_node_in_group(&"player") as Node2D
	if _target != null:
		global_position = _target.global_position
	SignalBus.camera_shake_requested.connect(_on_shake_requested)


func _exit_tree() -> void:
	if SignalBus.camera_shake_requested.is_connected(_on_shake_requested):
		SignalBus.camera_shake_requested.disconnect(_on_shake_requested)


func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group(&"player") as Node2D
	if _target != null:
		var half: Vector2 = GameState.ARENA_HALF_SIZE
		var desired: Vector2 = _target.global_position
		desired.x = clampf(desired.x, -half.x + 180.0, half.x - 180.0)
		desired.y = clampf(desired.y, -half.y + 120.0, half.y - 120.0)
		global_position = global_position.lerp(desired, clampf(follow_smooth * delta, 0.0, 1.0))

	if _shake_intensity > 0.05:
		offset = Vector2(
			randf_range(-_shake_intensity, _shake_intensity),
			randf_range(-_shake_intensity, _shake_intensity)
		)
		_shake_intensity = maxf(_shake_intensity - shake_decay * delta, 0.0)
	else:
		_shake_intensity = 0.0
		offset = Vector2.ZERO


func snap_to_target() -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group(&"player") as Node2D
	if _target != null:
		var half: Vector2 = GameState.ARENA_HALF_SIZE
		var desired: Vector2 = _target.global_position
		desired.x = clampf(desired.x, -half.x + 180.0, half.x - 180.0)
		desired.y = clampf(desired.y, -half.y + 120.0, half.y - 120.0)
		global_position = desired


func _on_shake_requested(intensity: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
