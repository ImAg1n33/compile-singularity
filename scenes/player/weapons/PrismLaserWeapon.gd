extends BaseWeapon

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

@export var damage: float = 22.0
@export var sub_ray_damage: float = 14.0
@export var base_fire_rate: float = 2.6
@export var max_hits: int = 3
@export var beam_width: float = 14.0
@export var split_count: int = 3
@export var split_range: float = 240.0
@export var beam_fade_duration: float = 0.12

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 560.0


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
	_fire_prism_laser(dir)


func _fire_prism_laser(dir: Vector2) -> void:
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

	var candidates: Array[Dictionary] = []
	var all_enemies: Array[Node] = get_tree().get_nodes_in_group(&"enemies")
	for node in all_enemies:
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
			candidates.append({"enemy": enemy, "dist": proj})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	var vfx_container: Node = get_vfx_container()
	var hits_done: int = 0
	var visual_end: Vector2 = actual_end
	for entry in candidates:
		if hits_done >= max_hits:
			break
		var target_enemy: Node2D = entry["enemy"] as Node2D
		if not is_instance_valid(target_enemy):
			continue
		hits_done += 1
		var hit_pos: Vector2 = target_enemy.global_position
		var rolled: Dictionary = roll_damage(damage)
		if target_enemy.has_method(&"take_damage"):
			target_enemy.call(&"take_damage", float(rolled["damage"]), dir * 100.0, &"prism_laser")
		if vfx_container != null:
			var spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
			vfx_container.add_child(spark)
			spark.global_position = hit_pos
			spark.call(&"setup_death_burst", Color("#A855FF"), 22.0)

		# 在击穿的敌人处折射出 3 道自动追踪附近敌人的短距副射线
		_spawn_split_rays(hit_pos, target_enemy)

		if hits_done == max_hits:
			visual_end = start_pos + dir * minf(float(entry["dist"]) + 16.0, beam_len)

	spawn_hitscan_beam(
		start_pos,
		visual_end,
		beam_width,
		Color(0.25, 1.55, 2.4, 0.96),
		Color(2.3, 2.2, 2.6, 1.0),
		beam_fade_duration
	)
	AudioManager.play_sfx(&"shoot_blue", randf_range(1.05, 1.25), -7.5)


func _spawn_split_rays(origin: Vector2, excluded_enemy: Node2D) -> void:
	var sub_candidates: Array[Dictionary] = []
	var max_d_sq: float = split_range * split_range
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node == excluded_enemy or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var d_sq: float = origin.distance_squared_to(enemy.global_position)
		if d_sq <= max_d_sq:
			sub_candidates.append({"enemy": enemy, "dist_sq": d_sq})

	sub_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var vfx_container: Node = get_vfx_container()
	var fired: int = 0
	for entry in sub_candidates:
		if fired >= split_count:
			break
		var sub_target: Node2D = entry["enemy"] as Node2D
		if not is_instance_valid(sub_target):
			continue
		fired += 1
		var end_pos: Vector2 = sub_target.global_position
		var sub_dir: Vector2 = (end_pos - origin).normalized()
		if sub_target.has_method(&"take_damage"):
			var rolled: Dictionary = roll_damage(sub_ray_damage)
			sub_target.call(&"take_damage", float(rolled["damage"]), sub_dir * 60.0, &"prism_sub")
		if vfx_container != null:
			var spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
			vfx_container.add_child(spark)
			spark.global_position = end_pos
			spark.call(&"setup_death_burst", Color("#00E5FF"), 14.0)
		spawn_hitscan_beam(
			origin,
			end_pos,
			7.5,
			Color(1.65, 0.4, 2.35, 0.92),
			Color(2.2, 2.0, 2.6, 1.0),
			beam_fade_duration
		)

	# 若附近不足 3 个可追踪目标，仍补足折射视觉光束
	while fired < split_count:
		var rand_end: Vector2 = origin + Vector2.from_angle(randf() * TAU) * randf_range(95.0, 145.0)
		spawn_hitscan_beam(
			origin,
			rand_end,
			5.5,
			Color(1.4, 0.4, 2.1, 0.55),
			Color(2.0, 1.8, 2.4, 0.65),
			beam_fade_duration
		)
		fired += 1


func _draw() -> void:
	_draw_aim_indicator(Color("#7C7CFF"), 32.0)
