extends Area2D

const HIT_CAPSULE_RADIUS: float = 11.0
const HOMING_DURATION: float = 0.32
const HOMING_TURN_RATE: float = 2.2
const HOMING_MIN_DOT: float = 0.5

var direction: Vector2 = Vector2.RIGHT
var speed: float = 900.0
var damage: float = 18.0
var bullet_color: Color = Color("#F0F6FF")
var lifetime: float = 1.1
var knockback_force: float = 135.0

var _elapsed: float = 0.0
var _consumed: bool = false
var _homing_target: Node2D = null
var _killer_source: StringName = &"blank_weapon"

# 可选病毒载荷（1 阶剧紫 / 2 阶极紫）
var _has_virus_payload: bool = false
var _virus_damage: float = 26.0
var _virus_radius: float = 85.0
var _virus_contagious: bool = false
var _virus_spawn_minion: bool = false


func _ready() -> void:
	collision_layer = 8 # layer 4: player_projectiles
	collision_mask = 5  # layer 1 (walls) | layer 3 (enemies)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func setup(
	p_direction: Vector2,
	p_speed: float = 900.0,
	p_damage: float = 18.0,
	p_color: Color = Color("#F0F6FF"),
	p_target: Node2D = null
) -> void:
	direction = p_direction.normalized() if p_direction.length_squared() > 0.001 else Vector2.RIGHT
	speed = p_speed
	damage = p_damage
	bullet_color = p_color
	_homing_target = p_target
	rotation = direction.angle()
	queue_redraw()


func set_virus_payload(dmg: float, radius: float, contagious: bool, spawn_minion: bool, source: StringName = &"purple_virus") -> void:
	_has_virus_payload = true
	_virus_damage = dmg
	_virus_radius = radius
	_virus_contagious = contagious
	_virus_spawn_minion = spawn_minion
	_killer_source = source


func _apply_hit_to_enemy(enemy: Node2D) -> void:
	if not is_instance_valid(enemy) or bool(enemy.get("is_dead")):
		return
	if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		return
	if _has_virus_payload and enemy.has_method(&"apply_virus"):
		enemy.call(&"apply_virus", _virus_damage, _virus_radius, _virus_contagious, _virus_spawn_minion, false, {}, null)
	if is_instance_valid(enemy) and not bool(enemy.get("is_dead")) and enemy.has_method(&"take_damage"):
		enemy.call(&"take_damage", damage, direction * knockback_force, _killer_source)


func _physics_process(delta: float) -> void:
	if _consumed:
		return

	# 前 0.32s 内对目标位于前方的敌人做极轻微追踪补正
	if _elapsed <= HOMING_DURATION and _homing_target != null and is_instance_valid(_homing_target):
		if not bool(_homing_target.get("is_dead")):
			var to_target: Vector2 = (_homing_target.global_position - global_position)
			if to_target.length_squared() > 1.0:
				var desired_dir: Vector2 = to_target.normalized()
				if direction.dot(desired_dir) > HOMING_MIN_DOT:
					var new_angle: float = rotate_toward(direction.angle(), desired_dir.angle(), HOMING_TURN_RATE * delta)
					direction = Vector2.from_angle(new_angle)
					rotation = new_angle

	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos + direction * speed * delta

	# 防高速穿墙射线检测
	var wall_limit_sq: float = prev_pos.distance_squared_to(next_pos)
	var hit_wall: bool = false
	var wall_hit_pos: Vector2 = next_pos
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space != null:
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(prev_pos, next_pos, 1)
		var wall_res: Dictionary = space.intersect_ray(ray)
		if not wall_res.is_empty():
			wall_hit_pos = wall_res["position"]
			wall_limit_sq = prev_pos.distance_squared_to(wall_hit_pos)
			hit_wall = true

	# 防高速穿透敌人扫掠检测（线段到敌人中心距离 <= enemy_radius + HIT_CAPSULE_RADIUS）
	var best_enemy: Node2D = null
	var best_t: float = 2.0
	var seg: Vector2 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()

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
			var e_radius: float = float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 14.0
			var hit_r: float = e_radius + HIT_CAPSULE_RADIUS
			if closest.distance_squared_to(enemy.global_position) <= hit_r * hit_r:
				var proj_dist_sq: float = prev_pos.distance_squared_to(closest)
				if proj_dist_sq <= wall_limit_sq + 1.0 and t < best_t:
					best_t = t
					best_enemy = enemy

	if best_enemy != null:
		_consumed = true
		global_position = prev_pos + seg * best_t
		_apply_hit_to_enemy(best_enemy)
		queue_free()
		return

	if hit_wall:
		_consumed = true
		global_position = wall_hit_pos
		queue_free()
		return

	global_position = next_pos
	_elapsed += delta
	if _elapsed >= lifetime:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if _consumed:
		return
	if body.is_in_group(&"enemies") and body.has_method(&"take_damage"):
		_consumed = true
		call_deferred(&"_apply_hit_to_enemy", body)
		queue_free()
	elif body is StaticBody2D:
		_consumed = true
		queue_free()


func _draw() -> void:
	var hdr: Color = Color(bullet_color.r * 1.9, bullet_color.g * 1.9, bullet_color.b * 1.9, 1.0)
	var tail: Color = Color(bullet_color.r * 1.2, bullet_color.g * 1.2, bullet_color.b * 1.2, 0.5)
	draw_line(Vector2(-28.0, 0.0), Vector2(-3.0, 0.0), tail, 3.6, true)
	var rect: Rect2 = Rect2(Vector2(-6.0, -3.2), Vector2(16.0, 6.4))
	draw_rect(rect, hdr, true)
	draw_rect(Rect2(Vector2(-2.0, -1.6), Vector2(9.0, 3.2)), Color(2.2, 2.2, 2.2, 1.0), true)
