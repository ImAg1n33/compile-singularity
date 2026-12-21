extends BaseWeapon

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

@export var damage: float = 18.0
@export var base_fire_rate: float = 2.5
@export var max_hits: int = 2 # 宽判定瞬发穿透激光：由近到远最多命中 2 个敌人
@export var beam_width: float = 14.0 # 宽幅判定总宽度（半宽 7px）
@export var beam_fade_duration: float = 0.12
@export var knockback_force: float = 110.0

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 550.0


func _process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	var atk_mult: float = get_total_attack_speed_multiplier()
	_cooldown = 1.0 / maxf(base_fire_rate * atk_mult, 0.2)
	var dir: Vector2 = (target.global_position - global_position).normalized()
	_fire_hitscan_laser(dir)


func _fire_hitscan_laser(dir: Vector2) -> void:
	var start_pos: Vector2 = global_position + dir * 18.0
	var max_end: Vector2 = start_pos + dir * attack_range
	var beam_half_width: float = beam_width * 0.5

	# 墙壁射线检测
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var actual_end: Vector2 = max_end
	if space != null:
		var ray_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(start_pos, max_end, 1)
		var wall_hit: Dictionary = space.intersect_ray(ray_query)
		if not wall_hit.is_empty():
			actual_end = wall_hit["position"]
	var beam_len: float = start_pos.distance_to(actual_end)

	# 宽度 14px 的瞬发穿透检测：按由近到远排序
	var candidates: Array[Dictionary] = []
	var enemies: Array[Node] = get_tree().get_nodes_in_group(&"enemies")
	for node in enemies:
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
		var perp_dist: float = absf(rel.cross(dir))
		if perp_dist <= e_radius + beam_half_width:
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
		var hit_world: Vector2 = target_enemy.global_position
		if target_enemy.has_method(&"take_damage"):
			var rolled: Dictionary = roll_damage(damage)
			target_enemy.call(&"take_damage", float(rolled["damage"]), dir * knockback_force, &"blue_laser")
		if vfx_container != null:
			var spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
			vfx_container.add_child(spark)
			spark.global_position = hit_world
			spark.call(&"setup_death_burst", GameState.COLOR_BLUE, 22.0)
		if hits_done == max_hits:
			visual_end = start_pos + dir * minf(float(entry["dist"]) + 16.0, beam_len)

	# 生成世界空间双层 HDR Line2D 激光束，0.12s 内 Tween 收细淡出
	_spawn_laser_beam(start_pos, visual_end, vfx_container)
	AudioManager.play_sfx(&"shoot_blue", randf_range(0.95, 1.12), -7.5)


func _spawn_laser_beam(start_pos: Vector2, end_pos: Vector2, vfx_container: Node) -> void:
	if vfx_container == null or not is_instance_valid(vfx_container):
		return

	# 外层高亮度青蓝辉光束
	var outer_beam: Line2D = Line2D.new()
	outer_beam.z_index = 11
	outer_beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer_beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer_beam.width = beam_width
	outer_beam.default_color = Color(0.0, 1.9, 2.3, 0.95)
	outer_beam.points = PackedVector2Array([start_pos, end_pos])

	# 内芯白热狙击光线
	var inner_beam: Line2D = Line2D.new()
	inner_beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	inner_beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	inner_beam.width = 4.5
	inner_beam.default_color = Color(2.4, 2.5, 2.6, 1.0)
	inner_beam.points = PackedVector2Array([start_pos, end_pos])
	outer_beam.add_child(inner_beam)

	vfx_container.add_child(outer_beam)

	# 枪口小火花
	var muzzle_spark: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
	vfx_container.add_child(muzzle_spark)
	muzzle_spark.global_position = start_pos
	muzzle_spark.call(&"setup_death_burst", GameState.COLOR_BLUE, 14.0)

	# 0.12s 内同步收细并淡出，完成后自动销毁
	var tw: Tween = outer_beam.create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(outer_beam, "width", 0.0, beam_fade_duration)
	tw.tween_property(inner_beam, "width", 0.0, beam_fade_duration)
	tw.tween_property(outer_beam, "modulate:a", 0.0, beam_fade_duration)
	tw.chain().tween_callback(outer_beam.queue_free)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_BLUE, 30.0)
