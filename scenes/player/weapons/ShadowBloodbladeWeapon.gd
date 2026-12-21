extends BaseWeapon

const BOOMERANG_SCENE: PackedScene = preload("res://scenes/player/weapons/BoomerangBlade.tscn")

@export var damage: float = 30.0
@export var fire_rate: float = 1.65
@export var lead_factor: float = 0.7

var _cooldown: float = 0.0


func _init() -> void:
	attack_range = 480.0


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
	var fire_dir: Vector2 = compute_lead_direction(muzzle_pos, target, 960.0, lead_factor)
	_throw_blade(muzzle_pos, fire_dir)


func _throw_blade(muzzle_pos: Vector2, dir: Vector2) -> void:
	var container: Node = get_projectiles_container()
	if container == null:
		return
	var blade: Node2D = BOOMERANG_SCENE.instantiate() as Node2D
	if container is Node2D:
		blade.position = (container as Node2D).to_local(muzzle_pos)
	else:
		blade.position = muzzle_pos
	container.add_child(blade)
	var rolled: Dictionary = roll_damage(damage)
	blade.call(&"setup", owner_player, dir, float(rolled["damage"]), true)
	AudioManager.play_sfx(&"boomerang", randf_range(0.95, 1.18), -7.0)


func _draw() -> void:
	_draw_aim_indicator(Color("#FF2E88"), 34.0)
