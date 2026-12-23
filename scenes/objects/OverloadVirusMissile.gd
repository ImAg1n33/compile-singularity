extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

var direction: Vector2 = Vector2.RIGHT
var speed: float = 780.0
var turn_rate: float = 12.0
var damage: float = 28.0
var lifetime: float = 2.5

var _target: Node2D = null
var _elapsed: float = 0.0
var _consumed: bool = false


func setup(p_direction: Vector2, p_damage: float = 28.0, p_target: Node2D = null) -> void:
	direction = p_direction.normalized() if p_direction.length_squared() > 0.001 else Vector2.RIGHT
	damage = p_damage
	_target = p_target
	rotation = direction.angle()
	queue_redraw()


func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d_sq: float = 900.0 * 900.0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var d_sq: float = global_position.distance_squared_to(enemy.global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = enemy
	return best


func _physics_process(delta: float) -> void:
	if _consumed or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		queue_free()
		return

	_elapsed += delta
	if _elapsed >= lifetime:
		queue_free()
		return

	if _target == null or not is_instance_valid(_target) or bool(_target.get("is_dead")):
		_target = _find_nearest_enemy()

	if _target != null and is_instance_valid(_target):
		var to_target: Vector2 = _target.global_position - global_position
		if to_target.length_squared() > 1.0:
			var desired_angle: float = to_target.angle()
			var new_angle: float = rotate_toward(direction.angle(), desired_angle, turn_rate * delta)
			direction = Vector2.from_angle(new_angle)
			rotation = new_angle

	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos + direction * speed * delta
	var seg: Vector2 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()

	# 扫掠命中防穿透
	if seg_len_sq > 0.0001:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			var enemy: Node2D = node as Node2D
			if bool(enemy.get("is_dead")):
				continue
			var rel: Vector2 = enemy.global_position - prev_pos
			var t: float = clampf(rel.dot(seg) / seg_len_sq, 0.0, 1.0)
			var closest: Vector2 = prev_pos + seg * t
			var hit_r: float = (float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 14.0) + 12.0
			if closest.distance_squared_to(enemy.global_position) <= hit_r * hit_r:
				_detonate_on(enemy, closest)
				return

	global_position = next_pos
	queue_redraw()


func _detonate_on(enemy: Node2D, hit_pos: Vector2) -> void:
	if _consumed:
		return
	_consumed = true
	if enemy.has_method(&"take_damage"):
		enemy.call(&"take_damage", damage, direction * 130.0, &"overload_missile")
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var burst: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		vfx_container.add_child(burst)
		burst.global_position = hit_pos
		burst.call(&"setup_death_burst", GameState.COLOR_PURPLE, 28.0)
	AudioManager.play_sfx(&"virus_pop", randf_range(1.15, 1.4), -8.0)
	queue_free()


func _draw() -> void:
	draw_line(Vector2(-24.0, 0.0), Vector2(-3.0, 0.0), Color(Scope.VIOLET, 0.36), 4.5, true)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(11.0, 0.0),
		Vector2(-2.0, -6.5),
		Vector2(-8.0, 0.0),
		Vector2(-2.0, 6.5),
	])
	draw_colored_polygon(pts, Color(Scope.VIOLET, 0.95))
	draw_circle(Vector2(2.0, 0.0), 3.0, Color(Scope.GLASS, 1.0))
