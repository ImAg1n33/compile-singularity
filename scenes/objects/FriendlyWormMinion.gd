extends Node2D

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

var move_speed: float = 360.0
var explosion_damage: float = 30.0
var explosion_radius: float = 70.0
var lifetime: float = 4.0
var spawn_epoch: int = -1

var _elapsed: float = 0.0
var _exploded: bool = false
var _spin: float = 0.0


func _ready() -> void:
	GameState.pending_friendly_minions = maxi(GameState.pending_friendly_minions - 1, 0)
	if (spawn_epoch >= 0 and spawn_epoch != GameState.spawn_epoch) or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		queue_free()
		return
	add_to_group(&"friendly_minions")
	queue_redraw()


func _process(delta: float) -> void:
	if _exploded or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		return
	_elapsed += delta
	_spin += delta * 14.0
	if _elapsed >= lifetime:
		_detonate()
		return

	var target: Node2D = _find_nearest_enemy()
	if target != null:
		var dir: Vector2 = (target.global_position - global_position).normalized()
		global_position += dir * move_speed * delta
		rotation = dir.angle()
		var hit_r: float = float(target.get("body_radius")) + 12.0 if target.get("body_radius") != null else 24.0
		if global_position.distance_squared_to(target.global_position) <= hit_r * hit_r:
			_detonate()
			return
	queue_redraw()


func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d_sq: float = 680.0 * 680.0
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


func _detonate() -> void:
	if _exploded:
		return
	_exploded = true
	var rad_sq: float = explosion_radius * explosion_radius
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		if enemy.global_position.distance_squared_to(global_position) <= rad_sq:
			var kb_dir: Vector2 = (enemy.global_position - global_position).normalized()
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", explosion_damage, kb_dir * 160.0, &"worm_minion")
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		vfx_container.add_child(vfx)
		vfx.global_position = global_position
		vfx.call(&"setup", explosion_radius, GameState.COLOR_PURPLE, 1)
	AudioManager.play_sfx(&"virus_pop", randf_range(1.1, 1.35), -8.0)
	queue_free()


func _draw() -> void:
	var s: float = 8.0 + sin(_spin) * 1.2
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(s * 1.3, 0.0),
		Vector2(0.0, -s * 0.72),
		Vector2(-s * 0.9, 0.0),
		Vector2(0.0, s * 0.72),
	])
	draw_colored_polygon(pts, Color(0.85, 0.25, 1.0, 0.85))
	draw_polyline(pts, Color(1.9, 0.9, 2.2, 1.0), 1.8, true)
	draw_circle(Vector2(2.0, 0.0), 2.2, Color(2.3, 2.1, 2.5, 1.0))
