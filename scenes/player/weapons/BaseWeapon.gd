class_name BaseWeapon
extends Node2D

@export var attack_range: float = 420.0

var owner_player: Node2D = null
var form_data: EvolutionFormData = null
var current_target: Node2D = null
var aim_angle: float = 0.0
var has_target: bool = false


func setup(p_player: Node2D, p_form: EvolutionFormData) -> void:
	owner_player = p_player
	form_data = p_form


func find_nearest_enemy(max_range: float = -1.0) -> Node2D:
	var search_range: float = max_range if max_range > 0.0 else attack_range
	var enemies: Array[Node] = get_tree().get_nodes_in_group(&"enemies")
	var best: Node2D = null
	var best_dist_sq: float = search_range * search_range
	var origin: Vector2 = owner_player.global_position if (owner_player != null and is_instance_valid(owner_player)) else global_position

	for node in enemies:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var d_sq: float = origin.distance_squared_to(enemy.global_position)
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best = enemy
	return best


func update_auto_target(delta: float) -> Node2D:
	var target: Node2D = find_nearest_enemy(attack_range)
	var prev_has: bool = has_target
	current_target = target
	if target != null and is_instance_valid(target):
		has_target = true
		var origin: Vector2 = owner_player.global_position if (owner_player != null and is_instance_valid(owner_player)) else global_position
		var desired_angle: float = (target.global_position - origin).angle()
		if not prev_has:
			aim_angle = desired_angle
		else:
			aim_angle = lerp_angle(aim_angle, desired_angle, clampf(delta * 18.0, 0.0, 1.0))
		queue_redraw()
	else:
		has_target = false
		if prev_has:
			queue_redraw()
	return current_target


func compute_lead_direction(
	muzzle_pos: Vector2,
	target: Node2D,
	bullet_speed: float,
	lead_factor: float = 0.7
) -> Vector2:
	if target == null or not is_instance_valid(target):
		return Vector2.from_angle(aim_angle)
	var dist: float = muzzle_pos.distance_to(target.global_position)
	var travel_time: float = dist / maxf(bullet_speed, 1.0)
	var target_vel: Vector2 = target.velocity if "velocity" in target else Vector2.ZERO
	var predicted_pos: Vector2 = target.global_position + target_vel * travel_time * lead_factor
	var offset: Vector2 = predicted_pos - muzzle_pos
	if offset.length_squared() < 0.001:
		return Vector2.from_angle(aim_angle)
	return offset.normalized()


func _draw_aim_indicator(indicator_color: Color, radius: float = 28.0) -> void:
	if not has_target:
		return
	var dir: Vector2 = Vector2.from_angle(aim_angle)
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var tip: Vector2 = dir * (radius + 9.0)
	var left_pt: Vector2 = dir * radius + perp * 5.0
	var right_pt: Vector2 = dir * radius - perp * 5.0
	var hdr: Color = Color(indicator_color.r * 1.65, indicator_color.g * 1.65, indicator_color.b * 1.65, 0.9)

	# 极细的弱锁定引导线
	if current_target != null and is_instance_valid(current_target):
		var target_local: Vector2 = to_local(current_target.global_position)
		draw_line(tip, target_local, Color(indicator_color.r, indicator_color.g, indicator_color.b, 0.2), 1.0, true)

	draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), hdr)


func get_total_attack_speed_multiplier() -> float:
	var form_mult: float = form_data.attack_speed_multiplier if form_data != null else 1.0
	var patch_mult: float = GameState.get_patch_attack_speed_mult()
	var overflow_mult: float = 1.0
	if owner_player != null and is_instance_valid(owner_player) and owner_player.has_method(&"get_overflow_as_mult"):
		overflow_mult = float(owner_player.call(&"get_overflow_as_mult"))
	return form_mult * patch_mult * overflow_mult


func roll_damage(base_dmg: float) -> Dictionary:
	var dmg_mult: float = form_data.damage_multiplier if form_data != null else 1.0
	var global_mult: float = GameState.get_permanent_overload_damage_mult()
	if owner_player != null and is_instance_valid(owner_player) and owner_player.has_method(&"get_total_damage_multiplier"):
		global_mult = float(owner_player.call(&"get_total_damage_multiplier"))
	var crit_chance: float = form_data.crit_chance_bonus if form_data != null else 0.0
	var is_crit: bool = crit_chance > 0.0 and randf() < crit_chance
	var final_dmg: float = base_dmg * dmg_mult * global_mult * (1.75 if is_crit else 1.0)
	return {"damage": final_dmg, "is_crit": is_crit}


func clear_enemy_bullets_in_arc(
	origin: Vector2,
	radius: float,
	center_angle: float,
	half_arc: float,
	spark_color: Color
) -> int:
	var cleared: int = 0
	var rad_sq: float = radius * radius
	var vfx_container: Node = get_vfx_container()
	var spark_scene: PackedScene = load("res://scenes/objects/ExplosionVFX.tscn") as PackedScene

	for node in get_tree().get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var bullet: Node2D = node as Node2D
		var diff: Vector2 = bullet.global_position - origin
		if diff.length_squared() > rad_sq:
			continue
		if half_arc < PI - 0.001:
			var angle_diff: float = absf(wrapf(diff.angle() - center_angle, -PI, PI))
			if angle_diff > half_arc:
				continue
		if vfx_container != null and spark_scene != null:
			var spark: Node2D = spark_scene.instantiate() as Node2D
			vfx_container.add_child(spark)
			spark.global_position = bullet.global_position
			spark.call(&"setup_death_burst", spark_color, 15.0)
		bullet.queue_free()
		cleared += 1

	if cleared > 0:
		AudioManager.play_sfx(&"hit", randf_range(1.45, 1.85), -10.5)
	return cleared


func spawn_hitscan_beam(
	start_pos: Vector2,
	end_pos: Vector2,
	outer_width: float,
	outer_color: Color,
	inner_color: Color,
	fade_duration: float = 0.12
) -> void:
	var vfx_container: Node = get_vfx_container()
	if vfx_container == null or not is_instance_valid(vfx_container):
		return
	var outer_beam: Line2D = Line2D.new()
	outer_beam.z_index = 11
	outer_beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	outer_beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	outer_beam.width = outer_width
	outer_beam.default_color = outer_color
	outer_beam.points = PackedVector2Array([start_pos, end_pos])

	var inner_beam: Line2D = Line2D.new()
	inner_beam.begin_cap_mode = Line2D.LINE_CAP_ROUND
	inner_beam.end_cap_mode = Line2D.LINE_CAP_ROUND
	inner_beam.width = outer_width * 0.32
	inner_beam.default_color = inner_color
	inner_beam.points = PackedVector2Array([start_pos, end_pos])
	outer_beam.add_child(inner_beam)

	vfx_container.add_child(outer_beam)

	var tw: Tween = outer_beam.create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(outer_beam, "width", 0.0, fade_duration)
	tw.tween_property(inner_beam, "width", 0.0, fade_duration)
	tw.tween_property(outer_beam, "modulate:a", 0.0, fade_duration)
	tw.chain().tween_callback(outer_beam.queue_free)


func get_projectiles_container() -> Node:
	var c: Node = get_tree().get_first_node_in_group(&"projectiles_container")
	if c != null:
		return c
	return get_tree().current_scene


func get_vfx_container() -> Node:
	var c: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if c != null:
		return c
	return get_tree().current_scene
