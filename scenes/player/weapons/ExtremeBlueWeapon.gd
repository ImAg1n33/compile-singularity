extends BaseWeapon

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

@export var damage: float = 28.0
@export var base_fire_rate: float = 3.3
@export var beam_width: float = 16.0
@export var beam_fade_duration: float = 0.12
@export var knockback_force: float = 125.0

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 640.0


func _process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	_cooldown = 1.0 / maxf(base_fire_rate * get_total_attack_speed_multiplier(), 0.2)
	var dir: Vector2 = (target.global_position - global_position).normalized()
	_fire_infinite_sniper(dir)


func _fire_infinite_sniper(dir: Vector2) -> void:
	var start_pos: Vector2 = global_position + dir * 20.0
	var max_end: Vector2 = start_pos + dir * attack_range
	var half_w: float = beam_width * 0.5

	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var actual_end: Vector2 = max_end
	if space != null:
		var ray_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(start_pos, max_end, 1)
		var wall_hit: Dictionary = space.intersect_ray(ray_query)
		if not wall_hit.is_empty():
			actual_end = wall_hit["position"]
	var beam_len: float = start_pos.distance_to(actual_end)

	# 无限穿透：按由近到远伤害射程内所有敌人
	var hits: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var rel: Vector2 = enemy.global_position - start_pos
		var proj: float = rel.dot(dir)
		if proj < -8.0 or proj > beam_len:
			continue
		var e_radius: float = float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 14.0
		if absf(rel.cross(dir)) <= e_radius + half_w:
			hits.append({"enemy": enemy, "dist": proj})

	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	var vfx_container: Node = get_vfx_container()
	for entry in hits:
		var enemy_node: Node2D = entry["enemy"] as Node2D
		if not is_instance_valid(enemy_node):
			continue
		var hit_pos: Vector2 = enemy_node.global_position
		var rolled: Dictionary = roll_damage(damage)
		if enemy_node.has_method(&"take_damage"):
			enemy_node.call(&"take_damage", float(rolled["damage"]), dir * knockback_force, &"extreme_blue")
		if vfx_container != null:
			var spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
			vfx_container.add_child(spark)
			spark.global_position = hit_pos
			spark.call(&"setup_death_burst", Color("#A8FAFF") if bool(rolled["is_crit"]) else GameState.COLOR_BLUE, 26.0 if bool(rolled["is_crit"]) else 20.0)

	spawn_hitscan_beam(
		start_pos,
		actual_end,
		beam_width,
		Color(0.15, 2.2, 2.5, 0.96),
		Color(2.6, 2.7, 2.8, 1.0),
		beam_fade_duration
	)
	AudioManager.play_sfx(&"shoot_blue", randf_range(1.12, 1.32), -6.5)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_BLUE, 34.0)
