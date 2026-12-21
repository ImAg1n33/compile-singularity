extends Node2D

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

var velocity: Vector2 = Vector2.ZERO
var blast_damage: float = 48.0
var blast_radius: float = 125.0
var depth: int = 0
var debris_radius: float = 16.0
var lifetime: float = 0.65
var decel: float = 620.0
var color: Color = Color("#FF2EA6")

var _elapsed: float = 0.0
var _exploded: bool = false
var _spin: float = 0.0


func _ready() -> void:
	# 不加入 enemies 组：不能被索敌、不伤玩家、不掉碎片、不计击杀
	add_to_group(&"hammer_debris")
	z_index = 6
	queue_redraw()


func setup(p_impulse: Vector2, p_damage: float, p_radius: float, p_depth: int = 0, p_color: Color = Color("#FF2EA6"), p_radius_body: float = 16.0) -> void:
	velocity = p_impulse
	blast_damage = p_damage
	blast_radius = p_radius
	depth = p_depth
	color = p_color
	debris_radius = p_radius_body
	_elapsed = 0.0
	_exploded = false
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		queue_free()
		return

	_elapsed += delta
	_spin += delta * 18.0
	if _elapsed >= lifetime or velocity.length() < 90.0:
		queue_free()
		return

	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos + velocity * delta
	velocity = velocity.move_toward(Vector2.ZERO, decel * delta)

	# 墙壁射线检测
	var hit_wall: bool = false
	var wall_pos: Vector2 = next_pos
	var wall_dist_sq: float = prev_pos.distance_squared_to(next_pos)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space != null:
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_pos, next_pos, 1)
		var w_res: Dictionary = space.intersect_ray(ray)
		if not w_res.is_empty():
			wall_pos = w_res["position"]
			wall_dist_sq = prev_pos.distance_squared_to(wall_pos)
			hit_wall = true

	# 扫掠检测首个有效敌人（防止高帧耗/高速穿透）
	var seg: Vector2 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()
	var best_enemy: Node2D = null
	var best_t: float = 2.0
	var best_pos: Vector2 = next_pos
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
			var e_rad: float = float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 16.0
			var hit_r: float = debris_radius + e_rad + 6.0
			if closest.distance_squared_to(enemy.global_position) <= hit_r * hit_r:
				var p_dist_sq: float = prev_pos.distance_squared_to(closest)
				if p_dist_sq <= wall_dist_sq + 1.0 and t < best_t:
					best_t = t
					best_enemy = enemy
					best_pos = closest

	if best_enemy != null:
		global_position = best_pos
		_explode()
		return
	if hit_wall:
		global_position = wall_pos
		_explode()
		return

	global_position = next_pos
	queue_redraw()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	var origin: Vector2 = global_position
	var rad_sq: float = blast_radius * blast_radius
	var next_depth: int = depth + 1

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			vfx.position = (vfx_container as Node2D).to_local(origin)
		else:
			vfx.position = origin
		vfx_container.add_child(vfx)
		vfx.call(&"setup", blast_radius, Color("#FF2EA6"), 2)
	AudioManager.play_sfx(&"hammer_slam", randf_range(0.95, 1.2), -5.5)
	SignalBus.camera_shake_requested.emit(5.5)

	# 爆炸伤害；存活目标按 depth 限制继续保龄球传递，残骸击杀不再生成新残骸
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		if enemy.global_position.distance_squared_to(origin) <= rad_sq:
			var kb_dir: Vector2 = (enemy.global_position - origin).normalized()
			if kb_dir.length_squared() < 0.001:
				kb_dir = Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", blast_damage, kb_dir * 320.0, &"bowling_blast")
			if next_depth < 2 and is_instance_valid(enemy) and not bool(enemy.get("is_dead")) and enemy.has_method(&"apply_bowling_launch"):
				enemy.call(&"apply_bowling_launch", kb_dir * 520.0, blast_damage * 0.85, blast_radius * 0.9, next_depth)

	queue_free()


func _draw() -> void:
	if _exploded:
		return
	var debris_count: int = get_tree().get_nodes_in_group(&"hammer_debris").size()
	var dir: Vector2 = velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.RIGHT
	if debris_count <= 8:
		draw_line(-dir * 32.0, Vector2.ZERO, Color(color.r * 1.4, color.g * 0.4, color.b * 1.4, 0.48), 8.0, true)
	var s: float = debris_radius * 0.72
	draw_set_transform(Vector2.ZERO, _spin, Vector2.ONE)
	var pts: PackedVector2Array = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
	draw_colored_polygon(pts, Color(color.r * 0.5, color.g * 0.15, color.b * 0.45, 0.85))
	var line_pts: PackedVector2Array = pts.duplicate()
	line_pts.append(pts[0])
	draw_polyline(line_pts, Color(2.1, 0.35, 1.4, 0.95), 2.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
