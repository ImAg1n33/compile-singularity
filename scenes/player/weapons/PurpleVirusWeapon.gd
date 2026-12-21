extends BaseWeapon

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/player/weapons/PlayerProjectile.tscn")

@export var damage: float = 14.0
@export var fire_rate: float = 3.2
@export var projectile_speed: float = 920.0
@export var lead_factor: float = 0.7
@export var virus_damage: float = 26.0
@export var virus_radius: float = 85.0

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 450.0


func _process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		has_target = false
		return

	var target: Node2D = update_auto_target(delta)
	_cooldown -= delta
	if _cooldown > 0.0 or target == null:
		return

	_cooldown = 1.0 / maxf(fire_rate * get_total_attack_speed_multiplier(), 0.2)
	var base_dir: Vector2 = (target.global_position - global_position).normalized()
	var muzzle_pos: Vector2 = global_position + base_dir * 20.0
	var fire_dir: Vector2 = compute_lead_direction(muzzle_pos, target, projectile_speed, lead_factor)
	_fire_virus_bolt(muzzle_pos, fire_dir, target)


func _fire_virus_bolt(muzzle_pos: Vector2, dir: Vector2, target: Node2D) -> void:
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
	proj.call(&"setup", dir, projectile_speed, float(rolled["damage"]), GameState.COLOR_PURPLE, target)
	proj.call(&"set_virus_payload", virus_damage, virus_radius, false, false, &"purple_virus")
	AudioManager.play_sfx(&"shoot_purple", randf_range(0.95, 1.15), -8.5)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_PURPLE, 28.0)
