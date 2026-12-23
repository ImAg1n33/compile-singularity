extends CharacterBody2D

const Scope := preload("res://scenes/ui/Scope.gd")
const ScopeTrail := preload("res://scenes/ui/ScopeTrail.gd")

const HIT_FLASH_SHADER: Shader = preload("res://assets/shaders/hit_flash.gdshader")
const FRAGMENT_SCENE: PackedScene = preload("res://scenes/objects/DataFragment.tscn")
const ENEMY_BULLET_SCENE: PackedScene = preload("res://scenes/enemies/EnemyBullet.tscn")
const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")
const FRIENDLY_MINION_SCENE: PackedScene = preload("res://scenes/objects/FriendlyWormMinion.tscn")

enum BruteState { APPROACH, TELEGRAPH, CHARGE, RECOVER }

const BRUTE_TRIGGER_DIST: float = 180.0
const BRUTE_TELEGRAPH_TIME: float = 0.75
const BRUTE_CHARGE_TIME: float = 0.42
const BRUTE_CHARGE_SPEED: float = 460.0
const BRUTE_RECOVER_TIME: float = 0.45
const BRUTE_DASH_LINE_LEN: float = 260.0

const TRACER_MIN_DIST: float = 240.0
const TRACER_MAX_DIST: float = 320.0
const TRACER_RETREAT_MAX_SPEED: float = 110.0
const TRACER_FIRE_INTERVAL: float = 2.8
const TRACER_TELEGRAPH_TIME: float = 0.25
const TRACER_BULLET_SPEED: float = 175.0

const WORM_FUSE_TRIGGER_DIST: float = 95.0
const WORM_FUSE_DURATION: float = 0.45
const WORM_BLAST_RADIUS: float = 95.0
const WORM_SLIDE_START_SPEED: float = 160.0
const WORM_SLIDE_END_SPEED: float = 30.0

const SEPARATION_RADIUS: float = 34.0
const SEPARATION_STRENGTH: float = 135.0
const FLASH_DURATION: float = 0.05
const MAX_FRIENDLY_MINIONS: int = 12

@export var data: EnemyData

var hp: float = 35.0
var max_hp: float = 35.0
var body_radius: float = 17.0
var is_dead: bool = false
var is_elite: bool = false

var _player_ref: Node2D = null
var _knockback_velocity: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _flash_material: ShaderMaterial = null
var _hurt_bar_timer: float = 0.0

# Brute 状态
var _brute_state: int = BruteState.APPROACH
var _state_timer: float = 0.0
var _charge_dir: Vector2 = Vector2.RIGHT

# Tracer 状态
var _fire_timer: float = 1.2
var _strafe_sign: float = 1.0
var _is_tracer_charging: bool = false

# Worm 状态
var _worm_fusing: bool = false
var _worm_fuse_timer: float = WORM_FUSE_DURATION
var _worm_fuse_dir: Vector2 = Vector2.RIGHT

# 病毒码状态（1 阶紫 / 2 阶极紫）
var _has_virus: bool = false
var _virus_timer: float = 0.0
var _virus_damage: float = 26.0
var _virus_radius: float = 85.0
var _virus_contagious: bool = false
var _virus_spawn_minion: bool = false
var _virus_triggered: bool = false
var _virus_immune_timer: float = 0.0
var _virus_visited: Dictionary = {}

# 保龄球轰飞状态（红紫·雪崩击穿）
var _bowling_active: bool = false
var _bowling_damage: float = 48.0
var _bowling_radius: float = 125.0
var _bowling_depth: int = 0
var _bowling_timer: float = 0.0

@onready var visual_root: Node2D = $VisualRoot
@onready var fill_poly: Polygon2D = $VisualRoot/FillPoly
@onready var outline_line: Line2D = $VisualRoot/OutlineLine
@onready var core_poly: Polygon2D = $VisualRoot/CorePoly
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 4 # layer 3: enemies
	collision_mask = 1  # layer 1: walls

	_flash_material = ShaderMaterial.new()
	_flash_material.shader = HIT_FLASH_SHADER
	_flash_material.set_shader_parameter(&"flash_color", Scope.AMBER)
	_flash_material.set_shader_parameter(&"flash_amount", 0.0)
	visual_root.material = _flash_material
	fill_poly.use_parent_material = true
	outline_line.use_parent_material = true
	core_poly.use_parent_material = true

	_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	_strafe_sign = -1.0 if randf() < 0.5 else 1.0
	_fire_timer = randf_range(0.6, 1.6)

	if data != null:
		setup(data, is_elite)


func setup(p_data: EnemyData, p_is_elite: bool = false) -> void:
	data = p_data
	is_elite = p_is_elite
	var scale_mult: float = 1.5 if is_elite else 1.0
	var hp_mult: float = 4.5 if is_elite else 1.0
	max_hp = data.max_hp * hp_mult
	hp = max_hp
	body_radius = data.body_radius * scale_mult

	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = body_radius
	collision_shape.shape = circle
	visual_root.scale = Vector2.ONE * scale_mult

	_build_visuals()
	queue_redraw()


func _build_visuals() -> void:
	var ink := Scope.channel(data.color_type)
	var r := data.body_radius
	var points: PackedVector2Array
	match data.color_type:
		GameState.CodeColor.RED:
			points = PackedVector2Array([Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)])
		GameState.CodeColor.BLUE:
			points = PackedVector2Array([Vector2(1.35 * r, 0), Vector2(-r, r), Vector2(-r, -r)])
		_:
			points = PackedVector2Array([Vector2(1.35 * r, 0), Vector2(0, r), Vector2(-1.35 * r, 0), Vector2(0, -r)])
	fill_poly.polygon = points
	fill_poly.color = Color(ink, 0.12)
	core_poly.visible = false
	outline_line.points = points
	outline_line.closed = true
	outline_line.width = 2.4
	outline_line.antialiased = true
	outline_line.default_color = ink
	outline_line.add_child(ScopeTrail.new())
	if data.color_type == GameState.CodeColor.PURPLE:
		for i in 2:
			var split := Line2D.new()
			split.points = PackedVector2Array([points[i], points[i + 2]])
			split.default_color = Color(ink, 0.78)
			split.width = 1.2
			split.antialiased = true
			outline_line.add_child(split)


func _physics_process(delta: float) -> void:
	if is_dead or data == null:
		return

	if GameState.is_intermission or GameState.is_victory:
		velocity = Vector2.ZERO
		return

	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_material != null:
			_flash_material.set_shader_parameter(&"flash_amount", 0.0)

	if _hurt_bar_timer > 0.0:
		_hurt_bar_timer -= delta

	if _virus_immune_timer > 0.0:
		_virus_immune_timer -= delta

	# 病毒码 1.5s 倒计时爆炸
	if _has_virus and not _virus_triggered:
		_virus_timer -= delta
		if _virus_timer <= 0.0:
			_trigger_virus_explosion()
			if is_dead:
				return

	# 保龄球轰飞撞击检测
	if _bowling_active:
		_bowling_timer -= delta
		if _check_bowling_collision() or _bowling_timer <= 0.0 or _knockback_velocity.length() < 140.0:
			if _bowling_active:
				_bowling_active = false

	_knockback_velocity = _knockback_velocity.move_toward(Vector2.ZERO, (620.0 if _bowling_active else 950.0) * delta)

	var ai_vel: Vector2 = Vector2.ZERO
	if _player_ref != null and is_instance_valid(_player_ref) and not GameState.is_game_over:
		match data.color_type:
			GameState.CodeColor.RED:
				ai_vel = _update_brute(delta, _player_ref.global_position)
			GameState.CodeColor.BLUE:
				ai_vel = _update_tracer(delta, _player_ref.global_position)
			_:
				ai_vel = _update_worm(delta, _player_ref.global_position)

	var sep: Vector2 = Vector2.ZERO
	if not (data.color_type == GameState.CodeColor.RED and _brute_state == BruteState.CHARGE) and not _worm_fusing and not _bowling_active:
		sep = _compute_separation()

	velocity = ai_vel + sep + _knockback_velocity
	move_and_slide()

	if data.color_type == GameState.CodeColor.RED and _brute_state == BruteState.CHARGE and get_slide_collision_count() > 0:
		_brute_state = BruteState.RECOVER
		_state_timer = BRUTE_RECOVER_TIME
	elif _bowling_active and get_slide_collision_count() > 0:
		_trigger_bowling_explosion()

	queue_redraw()


func _update_brute(delta: float, player_pos: Vector2) -> Vector2:
	var to_player: Vector2 = player_pos - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / maxf(dist, 0.001)

	match _brute_state:
		BruteState.APPROACH:
			visual_root.position = Vector2.ZERO
			visual_root.rotation = lerpf(visual_root.rotation, dir.angle(), clampf(delta * 5.0, 0.0, 1.0))
			if dist <= BRUTE_TRIGGER_DIST:
				_brute_state = BruteState.TELEGRAPH
				_state_timer = BRUTE_TELEGRAPH_TIME
				_charge_dir = dir
				visual_root.rotation = _charge_dir.angle()
				return Vector2.ZERO
			return dir * data.move_speed

		BruteState.TELEGRAPH:
			_state_timer -= delta
			visual_root.position = Vector2(randf_range(-2.2, 2.2), randf_range(-2.2, 2.2))
			if _state_timer <= 0.0:
				visual_root.position = Vector2.ZERO
				_brute_state = BruteState.CHARGE
				_state_timer = BRUTE_CHARGE_TIME
			return Vector2.ZERO

		BruteState.CHARGE:
			_state_timer -= delta
			visual_root.position = Vector2.ZERO
			if _state_timer <= 0.0:
				_brute_state = BruteState.RECOVER
				_state_timer = BRUTE_RECOVER_TIME
			return _charge_dir * BRUTE_CHARGE_SPEED

		BruteState.RECOVER:
			_state_timer -= delta
			visual_root.position = Vector2.ZERO
			if _state_timer <= 0.0:
				_brute_state = BruteState.APPROACH
			return dir * (data.move_speed * 0.25)

	return Vector2.ZERO


func _update_tracer(delta: float, player_pos: Vector2) -> Vector2:
	var to_player: Vector2 = player_pos - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / maxf(dist, 0.001)
	var tangent: Vector2 = Vector2(-dir.y, dir.x) * _strafe_sign

	visual_root.rotation = dir.angle()

	var move_vec: Vector2 = Vector2.ZERO
	if dist > TRACER_MAX_DIST:
		move_vec = dir * data.move_speed + tangent * (data.move_speed * 0.25)
	elif dist < TRACER_MIN_DIST:
		# 限制蓝怪被逼近后的后撤速度上限为 110 px/s，保证近战形态能稳定追上
		var retreat_dir: Vector2 = (-dir * 0.85 + tangent * 0.45).normalized()
		move_vec = retreat_dir * TRACER_RETREAT_MAX_SPEED
	else:
		move_vec = tangent * (data.move_speed * 0.72)

	_fire_timer -= delta
	_is_tracer_charging = _fire_timer <= TRACER_TELEGRAPH_TIME and _fire_timer > 0.0
	if _fire_timer <= 0.0:
		_fire_timer = TRACER_FIRE_INTERVAL
		_is_tracer_charging = false
		_fire_bullet(dir)

	return move_vec.limit_length(data.move_speed)


func _update_worm(delta: float, player_pos: Vector2) -> Vector2:
	var to_player: Vector2 = player_pos - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / maxf(dist, 0.001)
	var trigger_dist: float = WORM_FUSE_TRIGGER_DIST * (1.2 if is_elite else 1.0)

	if not _worm_fusing:
		visual_root.rotation = dir.angle()
		if dist <= trigger_dist:
			_worm_fusing = true
			_worm_fuse_timer = WORM_FUSE_DURATION
			_worm_fuse_dir = dir
			visual_root.rotation = _worm_fuse_dir.angle()
			AudioManager.play_sfx(&"worm_fuse", randf_range(0.95, 1.06), -13.0)
			return _worm_fuse_dir * WORM_SLIDE_START_SPEED
		return dir * data.move_speed
	else:
		_worm_fuse_timer -= delta
		visual_root.position = Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5))
		if _flash_material != null:
			var blink: float = 1.0 if sin(Time.get_ticks_msec() * 0.075) >= 0.0 else 0.15
			_flash_material.set_shader_parameter(&"flash_amount", blink)
		if _worm_fuse_timer <= 0.0:
			_worm_self_destruct()
			return Vector2.ZERO
		var wp: float = clampf(1.0 - _worm_fuse_timer / WORM_FUSE_DURATION, 0.0, 1.0)
		var slide_speed: float = lerpf(WORM_SLIDE_START_SPEED, WORM_SLIDE_END_SPEED, wp)
		return _worm_fuse_dir * slide_speed


func _worm_self_destruct() -> void:
	if is_dead:
		return
	is_dead = true
	var blast_rad: float = WORM_BLAST_RADIUS * (1.3 if is_elite else 1.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		if _player_ref.global_position.distance_squared_to(global_position) <= blast_rad * blast_rad:
			if _player_ref.has_method(&"take_damage"):
				_player_ref.call(&"take_damage", data.contact_damage)
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			vfx.position = (vfx_container as Node2D).to_local(global_position)
		else:
			vfx.position = global_position
		vfx_container.add_child(vfx)
		vfx.call(&"setup", blast_rad, GameState.COLOR_PURPLE, 1)
		var ring: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			ring.position = (vfx_container as Node2D).to_local(global_position)
		else:
			ring.position = global_position
		vfx_container.add_child(ring)
		ring.call(&"setup_shockwave", blast_rad * 1.05, Scope.VIOLET)
	AudioManager.play_sfx(&"virus_pop", randf_range(0.85, 1.05), -4.5)
	SignalBus.camera_shake_requested.emit(4.5)
	queue_free()


func _fire_bullet(dir: Vector2) -> void:
	var proj_container: Node = get_tree().get_first_node_in_group(&"projectiles_container")
	if proj_container == null:
		proj_container = get_parent()
	if proj_container == null:
		return
	var spawn_pos: Vector2 = global_position + dir * (body_radius + 8.0)
	var bullet: Node2D = ENEMY_BULLET_SCENE.instantiate() as Node2D
	# 必须先设置位置再 add_child()，避免子弹首帧在 (0, 0) 原点命中出生点主角
	if proj_container is Node2D:
		bullet.position = (proj_container as Node2D).to_local(spawn_pos)
	else:
		bullet.position = spawn_pos
	var dmg: float = data.projectile_damage if data.projectile_damage > 0.0 else 10.0
	proj_container.add_child(bullet)
	bullet.call(&"setup", dir, TRACER_BULLET_SPEED, dmg, GameState.COLOR_BLUE)


func _compute_separation() -> Vector2:
	var push: Vector2 = Vector2.ZERO
	var rad: float = SEPARATION_RADIUS * (1.35 if is_elite else 1.0)
	var rad_sq: float = rad * rad
	var neighbors: Array[Node] = get_tree().get_nodes_in_group(&"enemies")
	var checked: int = 0
	for node in neighbors:
		if node == self or not is_instance_valid(node) or not (node is Node2D):
			continue
		var other: Node2D = node as Node2D
		var diff: Vector2 = global_position - other.global_position
		var d_sq: float = diff.length_squared()
		if d_sq > 0.01 and d_sq < rad_sq:
			var d: float = sqrt(d_sq)
			push += (diff / d) * (1.0 - d / rad)
			checked += 1
			if checked >= 8:
				break
	return push.limit_length(1.2) * SEPARATION_STRENGTH


func get_contact_damage() -> float:
	if data == null:
		return 10.0
	return data.contact_damage


func apply_knockback(impulse: Vector2) -> void:
	_knockback_velocity += impulse


func apply_virus(
	dmg: float,
	radius: float,
	contagious: bool,
	spawn_minion: bool,
	from_spread: bool = false,
	spread_visited: Dictionary = {},
	source_node: Node2D = null
) -> bool:
	if is_dead:
		return false
	var my_id: int = get_instance_id()
	if from_spread:
		if _has_virus or _virus_immune_timer > 0.0 or spread_visited.has(my_id):
			return false
	elif _has_virus:
		# 武器持续补射不重置首次爆炸倒计时，仅刷新有效伤害、范围和能力并集
		_virus_damage = maxf(_virus_damage, dmg)
		_virus_radius = maxf(_virus_radius, radius)
		_virus_contagious = _virus_contagious or contagious
		_virus_spawn_minion = _virus_spawn_minion or spawn_minion
		return false

	_has_virus = true
	_virus_triggered = false
	_virus_timer = 1.5
	_virus_damage = dmg
	_virus_radius = radius
	_virus_contagious = contagious
	_virus_spawn_minion = spawn_minion
	_virus_visited = spread_visited.duplicate()
	_virus_visited[my_id] = true
	if from_spread:
		_virus_immune_timer = 0.25
	SignalBus.virus_infected.emit(self, source_node, from_spread)
	queue_redraw()
	return true


func _trigger_virus_explosion() -> void:
	if _virus_triggered:
		return
	_virus_triggered = true
	_has_virus = false
	_virus_immune_timer = 0.25
	var origin: Vector2 = global_position
	var dmg: float = _virus_damage
	var base_rad: float = _virus_radius
	var contagious: bool = _virus_contagious
	var spawn_minion: bool = _virus_spawn_minion
	var visited: Dictionary = _virus_visited.duplicate()
	visited[get_instance_id()] = true
	_virus_visited.clear()

	var rad: float = base_rad * (1.0 + (GameState.current_form.explosion_radius_bonus if GameState.current_form != null else 0.0))
	var rad_sq: float = rad * rad

	SignalBus.virus_exploded.emit(self, origin, dmg)

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			vfx.position = (vfx_container as Node2D).to_local(origin)
		else:
			vfx.position = origin
		vfx_container.add_child(vfx)
		vfx.call(&"setup", rad, GameState.COLOR_PURPLE, 1)
	AudioManager.play_sfx(&"virus_pop", randf_range(0.95, 1.2), -6.5)

	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node == self or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		if enemy.global_position.distance_squared_to(origin) <= rad_sq:
			var kb_dir: Vector2 = (enemy.global_position - origin).normalized()
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", dmg, kb_dir * 120.0, &"virus_pop")
			if contagious and is_instance_valid(enemy) and not bool(enemy.get("is_dead")) and enemy.has_method(&"apply_virus"):
				enemy.call(&"apply_virus", dmg, base_rad, true, true, true, visited, self)

	if spawn_minion:
		var current_minions: int = get_tree().get_nodes_in_group(&"friendly_minions").size() + GameState.pending_friendly_minions
		if current_minions < MAX_FRIENDLY_MINIONS:
			var parent_node: Node = vfx_container if vfx_container != null else get_parent()
			if parent_node != null:
				GameState.pending_friendly_minions += 1
				var minion: Node2D = FRIENDLY_MINION_SCENE.instantiate() as Node2D
				minion.set("spawn_epoch", GameState.spawn_epoch)
				if parent_node is Node2D:
					minion.position = (parent_node as Node2D).to_local(origin)
				else:
					minion.position = origin
				parent_node.call_deferred(&"add_child", minion)


func apply_bowling_launch(impulse: Vector2, impact_dmg: float, blast_radius: float = 125.0, depth: int = 0) -> void:
	if is_dead:
		return
	_knockback_velocity = impulse
	_bowling_active = true
	_bowling_damage = impact_dmg
	_bowling_radius = blast_radius
	_bowling_depth = depth
	_bowling_timer = 0.65


func _check_bowling_collision() -> bool:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node == self or not (node is Node2D):
			continue
		var other: Node2D = node as Node2D
		if bool(other.get("is_dead")):
			continue
		var hit_dist: float = body_radius + float(other.get("body_radius")) + 8.0
		if global_position.distance_squared_to(other.global_position) <= hit_dist * hit_dist:
			_trigger_bowling_explosion()
			return true
	return false


func _trigger_bowling_explosion() -> void:
	if not _bowling_active:
		return
	_bowling_active = false
	var origin: Vector2 = global_position
	var rad: float = _bowling_radius
	var rad_sq: float = rad * rad
	var dmg: float = _bowling_damage
	var next_depth: int = _bowling_depth + 1

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		vfx_container.add_child(vfx)
		vfx.global_position = origin
		vfx.call(&"setup", rad, Color("#FF2EA6"), 2)
	AudioManager.play_sfx(&"hammer_slam", randf_range(0.9, 1.15), -4.5)
	SignalBus.camera_shake_requested.emit(6.5)

	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or node == self or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		if enemy.global_position.distance_squared_to(origin) <= rad_sq:
			var kb_dir: Vector2 = (enemy.global_position - origin).normalized()
			if kb_dir.length_squared() < 0.001:
				kb_dir = Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", dmg, kb_dir * 320.0, &"bowling_blast")
			if next_depth < 2 and is_instance_valid(enemy) and not bool(enemy.get("is_dead")) and enemy.has_method(&"apply_bowling_launch"):
				enemy.call(&"apply_bowling_launch", kb_dir * 520.0, dmg * 0.85, rad * 0.9, next_depth)


func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, source: StringName = &"weapon") -> void:
	if is_dead:
		return
	hp -= amount
	SignalBus.damage_dealt.emit(self, amount, source)
	_knockback_velocity += knockback * (0.45 if is_elite else 1.0)
	_hurt_bar_timer = 2.0

	_flash_timer = FLASH_DURATION
	if _flash_material != null:
		_flash_material.set_shader_parameter(&"flash_amount", 1.0)
	var base_scale: float = 1.5 if is_elite else 1.0
	visual_root.scale = Vector2(1.18 * base_scale, 0.86 * base_scale)
	var tw: Tween = create_tween()
	tw.tween_property(visual_root, "scale", Vector2.ONE * base_scale, 0.09)

	if hp <= 0.0:
		_die(source)
	else:
		AudioManager.play_sfx(&"hit", randf_range(0.92, 1.15), -11.0)


func _spawn_fragment(c_type: int, val: int, large: bool) -> void:
	var frag_container: Node = get_tree().get_first_node_in_group(&"fragments_container")
	if frag_container == null:
		frag_container = get_parent()
	if frag_container == null:
		return
	var frag: Node2D = FRAGMENT_SCENE.instantiate() as Node2D
	if frag_container is Node2D:
		frag.position = (frag_container as Node2D).to_local(global_position)
	else:
		frag.position = global_position
	frag_container.add_child(frag)
	frag.call(&"setup", c_type, val, Vector2.from_angle(randf() * TAU), large)


func _die(killer_source: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	remove_from_group(&"enemies")
	AudioManager.play_sfx(&"enemy_die", randf_range(0.9, 1.12), -6.5)

	# 死亡瞬间触发病毒码爆炸
	if _has_virus and not _virus_triggered:
		_trigger_virus_explosion()

	if data != null:
		if is_elite:
			# 精英怪掉落 1 颗大型同色碎片（+5 能量，爆炸半径 ×1.4）
			_spawn_fragment(data.color_type, 5, true)
		else:
			for i in range(data.drop_count):
				_spawn_fragment(data.color_type, data.fragment_value, false)
			# 端口词条「数据溢出」：碎片掉落量 +50%
			if GameState.active_port != null and GameState.active_port.affix_id == &"data_overflow":
				if randf() < 0.5:
					_spawn_fragment(data.color_type, data.fragment_value, false)

		# P09 不稳定代码：主武器击杀 15% 概率额外掉 1 颗随机色碎片
		var is_primary_weapon_kill: bool = killer_source != &"explosion" and killer_source != &"virus_pop" and killer_source != &"worm_minion"
		var bonus_chance: float = GameState.get_bonus_drop_chance()
		if is_primary_weapon_kill and bonus_chance > 0.0 and randf() < bonus_chance:
			var rand_colors: Array[int] = [GameState.CodeColor.RED, GameState.CodeColor.BLUE, GameState.CodeColor.PURPLE]
			_spawn_fragment(rand_colors[randi() % rand_colors.size()], 1, false)

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null and data != null:
		var burst: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			burst.position = (vfx_container as Node2D).to_local(global_position)
		else:
			burst.position = global_position
		vfx_container.add_child(burst)
		burst.call(&"setup_death_burst", data.base_color, body_radius * 2.1)

	var c_type: int = data.color_type if data != null else GameState.CodeColor.RED
	SignalBus.enemy_killed.emit(self, c_type, killer_source)
	queue_free()


func _draw() -> void:
	if is_dead or data == null:
		return

	# 精英怪白色外描边光环
	if is_elite:
		var pulse_e: float = 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.06
		draw_arc(Vector2.ZERO, (body_radius + 7.0) * pulse_e, 0.0, TAU, 32, Scope.AMBER, 2.8, true)

	# 病毒码脉冲标记
	if _has_virus and not _virus_triggered:
		var vp: float = 1.0 + sin(Time.get_ticks_msec() * 0.02) * 0.2
		draw_arc(Vector2.ZERO, (body_radius + 5.0) * vp, 0.0, TAU, 16, Color(Scope.VIOLET, 0.9), 2.2, true)
		draw_circle(Vector2(0.0, -body_radius - 7.0), 4.0 * vp, Color(Scope.VIOLET, 1.0))

	# 保龄球轰飞拖影环
	if _bowling_active:
		draw_arc(Vector2.ZERO, body_radius + 6.0, 0.0, TAU, 18, Color(Scope.RED, 0.9), 3.0, true)

	# 红·防火墙：加粗高亮红色虚线冲锋预警轨 + 本体脉冲闪烁
	if data.color_type == GameState.CodeColor.RED and _brute_state == BruteState.TELEGRAPH:
		var progress: float = 1.0 - clampf(_state_timer / BRUTE_TELEGRAPH_TIME, 0.0, 1.0)
		var blink_r: float = 0.5 + 0.5 * sin(progress * TAU * 4.5)
		var warn_col: Color = Color(Scope.RED, lerpf(0.72, 1.0, progress))
		var hot_col: Color = Color("#FFF4D6", 0.45 + 0.45 * progress)
		var perp: Vector2 = _charge_dir.orthogonal()
		var start_p: Vector2 = _charge_dir * (body_radius + 4.0)
		var dash_len: float = 16.0
		var gap_len: float = 9.0
		var cursor: float = 0.0
		while cursor < BRUTE_DASH_LINE_LEN:
			var seg_end: float = minf(cursor + dash_len, BRUTE_DASH_LINE_LEN)
			var p0: Vector2 = start_p + _charge_dir * cursor
			var p1: Vector2 = start_p + _charge_dir * seg_end
			draw_line(p0, p1, warn_col, lerpf(3.2, 5.8, progress), true)
			draw_line(p0, p1, hot_col, 1.8, true)
			cursor += dash_len + gap_len
		var chev_d: float = 55.0
		while chev_d < BRUTE_DASH_LINE_LEN - 10.0:
			var cp: Vector2 = start_p + _charge_dir * chev_d
			draw_polyline(PackedVector2Array([cp - _charge_dir * 8.0 + perp * 8.0, cp, cp - _charge_dir * 8.0 - perp * 8.0]), warn_col, 2.4, true)
			chev_d += 70.0
		var pulse_s: float = body_radius * 0.78
		draw_rect(Rect2(Vector2(-pulse_s, -pulse_s), Vector2(pulse_s * 2.0, pulse_s * 2.0)), Color("#FF5A36", 0.25 + 0.55 * blink_r), true)
		var inner_s: float = pulse_s * 0.48
		draw_rect(Rect2(Vector2(-inner_s, -inner_s), Vector2(inner_s * 2.0, inner_s * 2.0)), Color("#FFF4D6", 0.30 + 0.50 * blink_r), true)
		var ring_r: float = lerpf(body_radius * 2.05, body_radius * 1.12, progress)
		draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 24, warn_col, 2.4, true)

	# 蓝·追踪探针：开火前 0.25s 尖端收缩聚能闪点
	if data.color_type == GameState.CodeColor.BLUE and _is_tracer_charging:
		var charge_t: float = 1.0 - clampf(_fire_timer / TRACER_TELEGRAPH_TIME, 0.0, 1.0)
		var aim_dir: Vector2 = Vector2.from_angle(visual_root.rotation)
		var muzzle: Vector2 = aim_dir * (body_radius * 1.38)
		var lock_r: float = lerpf(16.0, 5.0, charge_t)
		draw_arc(muzzle, lock_r, 0.0, TAU, 20, Color("#FF5A36", lerpf(0.55, 1.0, charge_t)), 2.0, true)
		for k in 4:
			var tv: Vector2 = Vector2.from_angle(visual_root.rotation + float(k) * PI * 0.5 + PI * 0.25)
			draw_line(muzzle + tv * (lock_r + 5.0), muzzle + tv * maxf(lock_r - 2.0, 2.0), Color("#FFF4D6", 0.85), 1.6, true)
		draw_circle(muzzle, lerpf(2.8, 6.2, charge_t), Color("#FF5A36", 0.92))
		draw_circle(muzzle, lerpf(1.4, 3.4, charge_t), Color("#FFF4D6", 1.0))

	# 紫·自爆蠕虫：0.45s 虚线 95px 紫色/暖白警戒圈 + 扩散填充进度环
	if data.color_type == GameState.CodeColor.PURPLE and _worm_fusing:
		var wp: float = clampf(1.0 - _worm_fuse_timer / WORM_FUSE_DURATION, 0.0, 1.0)
		var strobe: float = 0.5 + 0.5 * sin(wp * TAU * 5.5)
		var blast_r: float = WORM_BLAST_RADIUS * (1.3 if is_elite else 1.0)
		draw_circle(Vector2.ZERO, blast_r * wp, Color(Scope.VIOLET, 0.10 + 0.14 * wp))
		draw_arc(Vector2.ZERO, blast_r * wp, 0.0, TAU, 36, Color(Scope.VIOLET, 0.72 + 0.24 * strobe), 2.2, true)
		var segs: int = 24
		var seg_step: float = TAU / float(segs)
		for s in segs:
			var a0: float = float(s) * seg_step
			var a1: float = a0 + seg_step * 0.62
			var dash_col: Color = Color(Scope.VIOLET, 0.85 + 0.15 * strobe) if (s % 2 == 0) else Color("#FFF4D6", 0.78 * strobe)
			draw_arc(Vector2.ZERO, blast_r, a0, a1, 4, dash_col, 2.4, true)
		draw_circle(Vector2.ZERO, lerpf(5.0, 10.0, wp), Color("#FFF4D6", 0.55 + 0.45 * strobe))

	# 受伤后显示细长血条
	if (_hurt_bar_timer > 0.0 or is_elite) and hp < max_hp:
		var bar_w: float = body_radius * 2.2
		var bar_h: float = 4.5 if is_elite else 3.5
		var top_left: Vector2 = Vector2(-bar_w * 0.5, -body_radius - 13.0)
		var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		draw_rect(Rect2(top_left, Vector2(bar_w, bar_h)), Scope.GLASS, true)
		draw_rect(Rect2(top_left, Vector2(bar_w * ratio, bar_h)), Scope.channel(data.color_type), true)
