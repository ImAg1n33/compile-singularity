extends BaseWeapon

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/player/weapons/PlayerProjectile.tscn")

@export var damage: float = 18.0
@export var fire_rate: float = 3.0
@export var projectile_speed: float = 900.0
@export var lead_factor: float = 0.7

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 420.0


func _process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	var atk_mult: float = get_total_attack_speed_multiplier()
	_cooldown = 1.0 / maxf(fire_rate * atk_mult, 0.2)
	var base_dir: Vector2 = (target.global_position - global_position).normalized()
	var muzzle_pos: Vector2 = global_position + base_dir * 20.0
	var fire_dir: Vector2 = compute_lead_direction(muzzle_pos, target, projectile_speed, lead_factor)
	_fire_packet(muzzle_pos, fire_dir, target)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_WHITE, 26.0)


func _fire_packet(muzzle_pos: Vector2, dir: Vector2, target: Node2D) -> void:
	var container: Node = get_projectiles_container()
	if container == null:
		return
	var proj: Node2D = PROJECTILE_SCENE.instantiate() as Node2D
	if container is Node2D:
		proj.position = (container as Node2D).to_local(muzzle_pos)
	else:
		proj.position = muzzle_pos
	container.add_child(proj)
	var rolled: Dictionary = roll_damage(damage)
	proj.call(&"setup", dir, projectile_speed, float(rolled["damage"]), GameState.COLOR_WHITE, target)
	AudioManager.play_sfx(&"shoot_blank", randf_range(0.95, 1.08), -9.0)
