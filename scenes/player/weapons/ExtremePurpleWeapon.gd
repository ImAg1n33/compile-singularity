extends BaseWeapon

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/player/weapons/PlayerProjectile.tscn")

@export var damage: float = 16.0
@export var fire_rate: float = 3.5
@export var projectile_speed: float = 940.0
@export var lead_factor: float = 0.7
@export var virus_damage: float = 34.0
@export var virus_radius: float = 85.0 # 叠加形态 +35% 爆炸范围 -> 114.75px

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 470.0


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
	_fire_plague_bolt(muzzle_pos, fire_dir, target)


func _fire_plague_bolt(muzzle_pos: Vector2, dir: Vector2, target: Node2D) -> void:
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
	proj.call(&"setup", dir, projectile_speed, float(rolled["damage"]), Color("#D655FF"), target)
	proj.call(&"set_virus_payload", virus_damage, virus_radius, true, true, &"extreme_purple")
	AudioManager.play_sfx(&"shoot_purple", randf_range(0.85, 1.08), -7.5)


func _draw() -> void:
	_draw_aim_indicator(GameState.COLOR_PURPLE, 32.0)
