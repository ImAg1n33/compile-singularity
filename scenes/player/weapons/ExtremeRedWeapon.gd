extends BaseWeapon

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

@export var slash_radius: float = 270.0
@export var damage: float = 42.0
@export var fire_rate: float = 1.52 # 攻击间隔拉长约 15%（0.57s -> 0.66s）
@export var knockback_force: float = 420.0
@export var kills_per_heal: int = 15

var _cooldown: float = 0.0
var _kill_counter: int = 0
var _ring_timer: float = 0.0
var _ring_duration: float = 0.24


func _init() -> void:
	attack_range = 270.0


func _ready() -> void:
	SignalBus.enemy_killed.connect(_on_enemy_killed)


func _exit_tree() -> void:
	if SignalBus.enemy_killed.is_connected(_on_enemy_killed):
		SignalBus.enemy_killed.disconnect(_on_enemy_killed)


func _process(delta: float) -> void:
	if _ring_timer > 0.0:
		_ring_timer -= delta
		queue_redraw()

	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	_cooldown = 1.0 / maxf(fire_rate * get_total_attack_speed_multiplier(), 0.2)
	_perform_360_slash()


func _perform_360_slash() -> void:
	_ring_timer = _ring_duration
	AudioManager.play_sfx(&"shoot_red", randf_range(0.75, 0.92), -3.5)
	SignalBus.camera_shake_requested.emit(4.0)

	var rad_sq: float = slash_radius * slash_radius
	var kb_mult: float = form_data.knockback_multiplier if form_data != null else 1.25
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var to_enemy: Vector2 = enemy.global_position - global_position
		if to_enemy.length_squared() <= rad_sq:
			var dir: Vector2 = to_enemy.normalized() if to_enemy.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				var rolled: Dictionary = roll_damage(damage)
				enemy.call(&"take_damage", float(rolled["damage"]), dir * knockback_force * kb_mult, &"extreme_red")
	clear_enemy_bullets_in_arc(global_position, slash_radius, 0.0, PI, GameState.COLOR_RED)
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
				txt.global_position = owner_player.global_position + Vector2(0.0, -34.0)
				txt.call(&"setup_floating_text", "+1 HP", Color("#FF6E8A"), 0.7)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_RED, 38.0)
	if _ring_timer <= 0.0:
		return
	var t: float = 1.0 - clampf(_ring_timer / _ring_duration, 0.0, 1.0)
	var fade: float = 1.0 - t
	var outer_r: float = slash_radius * lerpf(0.45, 1.04, t)
	var inner_r: float = slash_radius * lerpf(0.2, 0.85, t)
	draw_circle(Vector2.ZERO, outer_r, Color(1.9, 0.18, 0.35, fade * 0.24))
	draw_arc(Vector2.ZERO, outer_r, 0.0, TAU, 56, Color(2.3, 0.45, 0.55, fade * 0.95), lerpf(10.0, 2.5, t), true)
	draw_arc(Vector2.ZERO, inner_r, 0.0, TAU, 48, Color(2.3, 1.85, 1.7, fade * 0.78), lerpf(4.0, 1.0, t), true)
