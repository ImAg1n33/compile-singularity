extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

var direction: Vector2 = Vector2.RIGHT
var speed: float = 820.0
var max_distance: float = 270.0
var damage: float = 18.0
var wave_half_width: float = 36.0
var knockback_force: float = 160.0

var _traveled: float = 0.0
var _hit_ids: Dictionary = {}


func setup(p_direction: Vector2, p_damage: float = 18.0, p_max_dist: float = 270.0) -> void:
	direction = p_direction.normalized() if p_direction.length_squared() > 0.001 else Vector2.RIGHT
	damage = p_damage
	max_distance = p_max_dist
	rotation = direction.angle()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		queue_free()
		return

	var prev_pos: Vector2 = global_position
	var step: float = speed * delta
	var next_pos: Vector2 = prev_pos + direction * step
	_traveled += step

	# 撞墙提前消散
	var hit_wall: bool = false
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space != null:
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_pos, next_pos, 1)
		var wall_res: Dictionary = space.intersect_ray(ray)
		if not wall_res.is_empty():
			next_pos = wall_res["position"]
			hit_wall = true

	var seg: Vector2 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")

	# 1. 穿透伤害路径上敌人（每个目标仅一次）
	if seg_len_sq > 0.0001:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			var enemy: Node2D = node as Node2D
			if bool(enemy.get("is_dead")):
				continue
			var eid: int = enemy.get_instance_id()
			if _hit_ids.has(eid):
				continue
			var rel: Vector2 = enemy.global_position - prev_pos
			var t: float = clampf(rel.dot(seg) / seg_len_sq, 0.0, 1.0)
			var closest: Vector2 = prev_pos + seg * t
			var hit_r: float = wave_half_width + (float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 14.0)
			if closest.distance_squared_to(enemy.global_position) <= hit_r * hit_r:
				_hit_ids[eid] = true
				if enemy.has_method(&"take_damage"):
					enemy.call(&"take_damage", damage, direction * knockback_force, &"crimson_wave")

		# 2. 清除碰触到的敌方普通弹幕并生成电火花
		for bnode in get_tree().get_nodes_in_group(&"enemy_bullets"):
			if not is_instance_valid(bnode) or not (bnode is Node2D):
				continue
			var bullet: Node2D = bnode as Node2D
			var brel: Vector2 = bullet.global_position - prev_pos
			var bt: float = clampf(brel.dot(seg) / seg_len_sq, 0.0, 1.0)
			var bclosest: Vector2 = prev_pos + seg * bt
			if bclosest.distance_squared_to(bullet.global_position) <= (wave_half_width + 8.0) * (wave_half_width + 8.0):
				if vfx_container != null:
					var spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
					vfx_container.add_child(spark)
					spark.global_position = bullet.global_position
					spark.call(&"setup_death_burst", GameState.COLOR_RED, 15.0)
				bullet.queue_free()

	global_position = next_pos
	if hit_wall or _traveled >= max_distance:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade: float = clampf(1.0 - (_traveled / maxf(max_distance, 1.0)) * 0.72, 0.25, 1.0)
	var arc_r: float = 34.0
	draw_arc(Vector2(-12.0, 0.0), arc_r, -PI * 0.42, PI * 0.42, 18, Color(Scope.RED, fade * 0.85), 8.0, true)
	draw_arc(Vector2(-8.0, 0.0), arc_r - 2.0, -PI * 0.36, PI * 0.36, 16, Color(Scope.RED, fade * 0.46), 2.8, true)
