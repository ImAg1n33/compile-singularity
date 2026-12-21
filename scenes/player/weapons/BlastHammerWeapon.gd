extends BaseWeapon

const HAMMER_DEBRIS_SCENE: PackedScene = preload("res://scenes/player/weapons/HammerDebris.tscn")

@export var slash_radius: float = 220.0
@export var slash_arc_deg: float = 150.0
@export var damage: float = 36.0 # 形态再叠加 damage_multiplier = 1.3 -> 46.8
@export var fire_rate: float = 1.45
@export var launch_speed: float = 720.0
@export var bowling_blast_damage: float = 48.0
@export var bowling_blast_radius: float = 125.0

var _cooldown: float = 0.0
var _swing_timer: float = 0.0
var _swing_duration: float = 0.22
var _swing_angle: float = 0.0


func _init() -> void:
	attack_range = 220.0


func _process(delta: float) -> void:
	if _swing_timer > 0.0:
		_swing_timer -= delta
		queue_redraw()

	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	_cooldown = 1.0 / maxf(fire_rate * get_total_attack_speed_multiplier(), 0.2)
	var dir: Vector2 = (target.global_position - global_position).normalized()
	_perform_hammer_slam(dir)


func _perform_hammer_slam(dir: Vector2) -> void:
	_swing_angle = dir.angle()
	_swing_timer = _swing_duration
	AudioManager.play_sfx(&"hammer_slam", randf_range(0.92, 1.08), -4.5)
	SignalBus.camera_shake_requested.emit(5.0)

	var half_arc: float = deg_to_rad(slash_arc_deg * 0.5)
	var rad_sq: float = slash_radius * slash_radius
	var kb_mult: float = form_data.knockback_multiplier if form_data != null else 2.0
	var blast_rad: float = bowling_blast_radius * (1.0 + (form_data.explosion_radius_bonus if form_data != null else 0.2))

	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var to_enemy: Vector2 = enemy.global_position - global_position
		if to_enemy.length_squared() > rad_sq:
			continue
		var e_dir: Vector2 = to_enemy.normalized() if to_enemy.length_squared() > 0.001 else dir
		var angle_diff: float = absf(wrapf(e_dir.angle() - _swing_angle, -PI, PI))
		if angle_diff <= half_arc:
			var rolled: Dictionary = roll_damage(damage)
			var impulse: Vector2 = e_dir * launch_speed * (kb_mult * 0.55)
			var is_boss: bool = enemy.is_in_group(&"boss")
			var enemy_pos: Vector2 = enemy.global_position
			var enemy_rad: float = float(enemy.get("body_radius")) if enemy.get("body_radius") != null else 16.0
			var enemy_col: Color = Color("#FF2EA6")
			if enemy.get("data") != null:
				enemy_col = enemy.get("data").base_color
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", float(rolled["damage"]), Vector2.ZERO, &"blast_hammer")
			if is_instance_valid(enemy) and not bool(enemy.get("is_dead")):
				if enemy.has_method(&"apply_bowling_launch"):
					enemy.call(&"apply_bowling_launch", impulse, bowling_blast_damage, blast_rad, 0)
			elif not is_boss and GameState.hammer_debris_enabled:
				_spawn_debris(enemy_pos, impulse, bowling_blast_damage, blast_rad, enemy_col, enemy_rad)
	clear_enemy_bullets_in_arc(global_position, slash_radius, _swing_angle, half_arc, Color("#FF44CC"))
	queue_redraw()


func _spawn_debris(world_pos: Vector2, impulse: Vector2, blast_dmg: float, blast_rad: float, col: Color, body_rad: float) -> void:
	var container: Node = get_projectiles_container()
	if container == null:
		return
	var debris: Node2D = HAMMER_DEBRIS_SCENE.instantiate() as Node2D
	if container is Node2D:
		debris.position = (container as Node2D).to_local(world_pos)
	else:
		debris.position = world_pos
	container.add_child(debris)
	debris.call(&"setup", impulse, blast_dmg, blast_rad, 0, col, body_rad)


func _draw() -> void:
	_draw_aim_indicator(Color("#E633FF"), 36.0)
	if _swing_timer <= 0.0:
		return
	var t: float = 1.0 - clampf(_swing_timer / _swing_duration, 0.0, 1.0)
	var fade: float = 1.0 - t
	var half_arc: float = deg_to_rad(slash_arc_deg * 0.5)
	var start_a: float = _swing_angle - half_arc
	var end_a: float = _swing_angle + half_arc
	var outer_r: float = slash_radius * lerpf(0.75, 1.06, t)
	var inner_r: float = slash_radius * lerpf(0.28, 0.72, t)
	var steps: int = 22
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(steps + 1):
		pts.append(Vector2.from_angle(lerpf(start_a, end_a, float(i) / float(steps))) * outer_r)
	for i in range(steps, -1, -1):
		var frac: float = float(i) / float(steps)
		pts.append(Vector2.from_angle(lerpf(start_a, end_a, frac)) * lerpf(outer_r * 0.94, inner_r, sin(frac * PI)))
	draw_colored_polygon(pts, Color(1.85, 0.25, 1.4, fade * 0.4))
	draw_arc(Vector2.ZERO, outer_r, start_a, end_a, 28, Color(2.2, 0.4, 1.7, fade * 0.96), lerpf(10.0, 2.5, t), true)
	draw_arc(Vector2.ZERO, outer_r - 6.0, start_a + 0.06, end_a - 0.06, 24, Color(2.3, 1.9, 2.2, fade * 0.8), lerpf(3.2, 0.8, t), true)
