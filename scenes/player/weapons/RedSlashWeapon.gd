extends BaseWeapon

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")
const CRIMSON_WAVE_SCENE: PackedScene = preload("res://scenes/player/weapons/CrimsonWave.tscn")

@export var slash_radius: float = 220.0
@export var slash_arc_deg: float = 135.0
@export var wave_range: float = 270.0
@export var wave_damage: float = 18.0
@export var damage: float = 26.0
@export var fire_rate: float = 1.85
@export var knockback_force: float = 360.0
@export var kills_per_heal: int = 15

var _cooldown: float = 0.0
var _kill_counter: int = 0
var _slash_timer: float = 0.0
var _slash_duration: float = 0.18
var _slash_angle: float = 0.0
var _slash_flip: float = 1.0


func _init() -> void:
	attack_range = 220.0


func _ready() -> void:
	SignalBus.enemy_killed.connect(_on_enemy_killed)


func _exit_tree() -> void:
	if SignalBus.enemy_killed.is_connected(_on_enemy_killed):
		SignalBus.enemy_killed.disconnect(_on_enemy_killed)


func _process(delta: float) -> void:
	if _slash_timer > 0.0:
		_slash_timer -= delta
		queue_redraw()

	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	var atk_mult: float = get_total_attack_speed_multiplier()
	_cooldown = 1.0 / maxf(fire_rate * atk_mult, 0.2)
	var dir: Vector2 = (target.global_position - global_position).normalized()
	_perform_slash(dir)


func _perform_slash(dir: Vector2) -> void:
	_slash_angle = dir.angle()
	_slash_timer = _slash_duration
	_slash_flip = -_slash_flip
	AudioManager.play_sfx(&"shoot_red", randf_range(0.92, 1.08), -5.0)

	var half_arc: float = deg_to_rad(slash_arc_deg * 0.5)
	var rad_sq: float = slash_radius * slash_radius
	var enemies: Array[Node] = get_tree().get_nodes_in_group(&"enemies")

	for node in enemies:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var to_enemy: Vector2 = enemy.global_position - global_position
		var dist_sq: float = to_enemy.length_squared()
		if dist_sq > rad_sq:
			continue
		var e_dir: Vector2 = to_enemy.normalized() if dist_sq > 0.001 else dir
		var angle_diff: float = absf(wrapf(e_dir.angle() - _slash_angle, -PI, PI))
		if angle_diff <= half_arc:
			if enemy.has_method(&"take_damage"):
				var rolled: Dictionary = roll_damage(damage)
				enemy.call(&"take_damage", float(rolled["damage"]), e_dir * knockback_force, &"red_slash")

	# 劈斩消弹：清除扇形范围内的敌方普通弹幕
	clear_enemy_bullets_in_arc(global_position, slash_radius, _slash_angle, half_arc, GameState.COLOR_RED)

	# 发射一道向前延伸至 270px 的短距猩红剑气波
	var proj_container: Node = get_projectiles_container()
	if proj_container != null:
		var wave: Node2D = CRIMSON_WAVE_SCENE.instantiate() as Node2D
		var spawn_pos: Vector2 = global_position + dir * 24.0
		if proj_container is Node2D:
			wave.position = (proj_container as Node2D).to_local(spawn_pos)
		else:
			wave.position = spawn_pos
		proj_container.add_child(wave)
		var w_rolled: Dictionary = roll_damage(wave_damage)
		wave.call(&"setup", dir, float(w_rolled["damage"]), wave_range)

	queue_redraw()


func _on_enemy_killed(_enemy: Node2D, _color_type: int, _killer_source: StringName) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		return
	_kill_counter += 1
	if _kill_counter >= kills_per_heal:
		_kill_counter -= kills_per_heal
		if owner_player != null and is_instance_valid(owner_player) and owner_player.has_method(&"heal"):
			owner_player.call(&"heal", 1.0)
			var vfx_container: Node = get_vfx_container()
			if vfx_container != null:
				var txt: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
				vfx_container.add_child(txt)
				txt.global_position = owner_player.global_position + Vector2(0.0, -30.0)
				txt.call(&"setup_floating_text", "+1 HP", Color("#FF6E8A"), 0.7)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_RED, 34.0)
	if _slash_timer <= 0.0:
		return
	var t: float = 1.0 - clampf(_slash_timer / _slash_duration, 0.0, 1.0)
	var fade: float = 1.0 - t
	var half_arc: float = deg_to_rad(slash_arc_deg * 0.5)
	var start_a: float = _slash_angle - half_arc
	var end_a: float = _slash_angle + half_arc

	var outer_r: float = slash_radius * lerpf(0.82, 1.05, t)
	var inner_r: float = slash_radius * lerpf(0.32, 0.78, t)
	var steps: int = 22
	var pts: PackedVector2Array = PackedVector2Array()

	for i in range(steps + 1):
		var frac: float = float(i) / float(steps)
		var a: float = lerpf(start_a, end_a, frac)
		pts.append(Vector2.from_angle(a) * outer_r)
	for i in range(steps, -1, -1):
		var frac_in: float = float(i) / float(steps)
		var a_in: float = lerpf(start_a, end_a, frac_in)
		var taper: float = sin(frac_in * PI)
		var r_here: float = lerpf(outer_r * 0.96, inner_r, taper)
		pts.append(Vector2.from_angle(a_in) * r_here)

	draw_colored_polygon(pts, Color(1.9, 0.25, 0.45, fade * 0.42))
	draw_arc(Vector2.ZERO, outer_r, start_a, end_a, 28, Color(2.2, 0.5, 0.65, fade * 0.95), lerpf(7.0, 2.0, t), true)
	draw_arc(Vector2.ZERO, outer_r - 5.0, start_a + 0.06, end_a - 0.06, 24, Color(2.2, 1.8, 1.8, fade * 0.8), lerpf(2.8, 0.8, t), true)
