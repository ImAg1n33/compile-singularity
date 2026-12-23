extends CharacterBody2D

const Scope := preload("res://scenes/ui/Scope.gd")

const HIT_FLASH_SHADER: Shader = preload("res://assets/shaders/hit_flash.gdshader")
const ENEMY_BULLET_SCENE: PackedScene = preload("res://scenes/enemies/EnemyBullet.tscn")
const BOSS_LASER_SCENE: PackedScene = preload("res://scenes/enemies/BossLaserHazard.tscn")
const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")
const FRAGMENT_SCENE: PackedScene = preload("res://scenes/objects/DataFragment.tscn")

const COLOR_PLATINUM: Color = Scope.WHITE
const COLOR_GOLD: Color = Scope.AMBER
const COLOR_DANGER: Color = Scope.RED

const FIREWALL_TARGET_INSET: float = 0.18
const FIREWALL_SHRINK_DURATION: float = 2.5
const CHARGE_TELEGRAPH_TIME: float = 0.85
const CHARGE_DURATION: float = 0.62
const CHARGE_SPEED: float = 560.0
const BULLET_SPEED_P1: float = 220.0
const BULLET_SPEED_P3: float = 225.0
const BULLET_SPEED_TRANSITION: float = 185.0
const CONTACT_DAMAGE: float = 16.0

@export var max_hp: float = 3200.0
@export var boss_name: String = "核心杀毒网关"

var hp: float = 3200.0
var phase: int = 1
var body_radius: float = 54.0
var is_dead: bool = false
var is_bowling_launched: bool = false

var _knockback_velocity: Vector2 = Vector2.ZERO
var _flash_timer: float = 0.0
var _flash_material: ShaderMaterial = null
var _spin: float = 0.0
var _patrol_time: float = 0.0
var _ring_angle: float = 0.0

var _attack_timer: float = 1.1
var _pattern_step: int = 0
var _escort_timer: float = 2.5
var _spiral_followup_timer: float = 0.0
var _spiral_followup_pending: bool = false

# 冲锋状态（P2 / P3）
var _charge_state: int = 0 # 0=idle, 1=telegraph, 2=dashing
var _charge_timer: float = 0.0
var _charge_dir: Vector2 = Vector2.DOWN

# 收缩防火墙（P3）
var _firewall_inset: float = 0.0
var _firewall_active: bool = false

# 病毒标记支持（紫系流派）
var _virus_active: bool = false
var _virus_timer: float = 0.0
var _virus_damage: float = 0.0

var _player_ref: Node2D = null
var _spawner_ref: Node = null
var _projectiles_container: Node = null
var _vfx_container: Node = null
var _fragments_container: Node = null
var _next_shed_ratio: float = 0.90
var _shed_color_cursor: int = 0
var _shed_rng: RandomNumberGenerator = RandomNumberGenerator.new()

@onready var visual_root: Node2D = $VisualRoot
@onready var outer_ring: Line2D = $VisualRoot/OuterRing
@onready var inner_poly: Polygon2D = $VisualRoot/InnerPoly
@onready var inner_line: Line2D = $VisualRoot/InnerLine


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"boss")
	collision_layer = 4 # layer 3: enemies
	collision_mask = 1  # layer 1: walls

	hp = max_hp
	_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	_spawner_ref = get_tree().get_first_node_in_group(&"spawner")
	_projectiles_container = get_tree().get_first_node_in_group(&"projectiles_container")
	_vfx_container = get_tree().get_first_node_in_group(&"vfx_container")
	_fragments_container = get_tree().get_first_node_in_group(&"fragments_container")
	_shed_rng.seed = 60601

	_flash_material = ShaderMaterial.new()
	_flash_material.shader = HIT_FLASH_SHADER
	_flash_material.set_shader_parameter(&"flash_color", Scope.AMBER)
	_flash_material.set_shader_parameter(&"flash_amount", 0.0)
	visual_root.material = _flash_material
	outer_ring.use_parent_material = true
	inner_poly.use_parent_material = true
	inner_line.use_parent_material = true

	_build_geometry()
	SignalBus.boss_spawned.emit(boss_name, max_hp)
	SignalBus.boss_hp_changed.emit(hp, max_hp, phase)


func _exit_tree() -> void:
	# 确保 Boss 提前卸载或重开时时间缩放与防火墙绝对归位
	if is_dead and not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0


func _build_geometry() -> void:
	var outer_pts: PackedVector2Array = PackedVector2Array()
	var outer_count: int = 12
	for i in range(outer_count):
		var a: float = TAU * float(i) / float(outer_count)
		var r: float = 74.0 if i % 2 == 0 else 60.0
		outer_pts.append(Vector2.from_angle(a) * r)
	outer_ring.points = outer_pts
	outer_ring.closed = true
	outer_ring.width = 4.5
	outer_ring.default_color = COLOR_GOLD

	var inner_pts: PackedVector2Array = PackedVector2Array()
	for i in range(8):
		var a2: float = TAU * float(i) / 8.0 + PI * 0.125
		inner_pts.append(Vector2.from_angle(a2) * 46.0)
	inner_poly.polygon = inner_pts
	inner_poly.color = Color(Scope.AMBER, 0.12)
	inner_line.points = inner_pts
	inner_line.closed = true
	inner_line.width = 3.8
	inner_line.default_color = Color(Scope.AMBER, 0.85)


func get_contact_damage() -> float:
	return CONTACT_DAMAGE


func apply_knockback(impulse: Vector2) -> void:
	_knockback_velocity += impulse * 0.08


func apply_bowling_launch(impulse: Vector2, impact_dmg: float, _blast_radius: float = 125.0, depth: int = 0) -> void:
	# Boss 对保龄球轰飞具备高抗性，绝不当作飞行小怪；仅主锤直接命中（depth==0）结算一次折算伤害
	if is_dead:
		return
	apply_knockback(impulse * 0.25)
	if depth == 0 and impact_dmg > 0.0:
		take_damage(impact_dmg * 0.55, Vector2.ZERO, &"bowling_impact")


func apply_virus(
	dmg: float,
	_radius: float = 85.0,
	_contagious: bool = false,
	_spawn_minion: bool = false,
	from_spread: bool = false,
	_spread_visited: Dictionary = {},
	source_node: Node2D = null
) -> bool:
	# Boss 使用自身延迟单体标记逻辑，不成为无限传播或孵化源
	return apply_virus_mark(1.5, dmg, from_spread, source_node)


func apply_virus_mark(duration: float, explosion_damage: float, from_spread: bool = false, source_node: Node2D = null) -> bool:
	if is_dead:
		return false
	if _virus_active:
		# 持续命中只更新有效伤害，不无限重设首次倒计时
		_virus_damage = maxf(_virus_damage, explosion_damage)
		return false
	_virus_active = true
	_virus_timer = duration
	_virus_damage = explosion_damage
	SignalBus.virus_infected.emit(self, source_node, from_spread)
	queue_redraw()
	return true


func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, source: StringName = &"") -> void:
	if is_dead or GameState.is_game_over or GameState.is_victory:
		return

	hp = maxf(hp - amount, 0.0)
	SignalBus.damage_dealt.emit(self, amount, source)
	if knockback.length_squared() > 0.0:
		apply_knockback(knockback)

	_flash_timer = 0.055
	if _flash_material != null:
		_flash_material.set_shader_parameter(&"flash_amount", 1.0)
	AudioManager.play_sfx(&"hit", randf_range(0.75, 0.95), -9.0)

	_check_phase_transition()
	if hp > 0.0:
		_check_hp_fragment_shed()
	SignalBus.boss_hp_changed.emit(hp, max_hp, phase)

	if hp <= 0.0:
		_die_boss()


func _check_phase_transition() -> void:
	var ratio: float = hp / maxf(max_hp, 1.0)
	var new_phase: int = phase
	if ratio <= 0.35:
		new_phase = 3
	elif ratio <= 0.70:
		new_phase = 2

	if new_phase > phase:
		var crossed_phases: int = new_phase - phase
		phase = new_phase
		if phase == 3:
			_firewall_active = true
			_escort_timer = minf(_escort_timer, 2.0)
		AudioManager.play_sfx(&"boss_phase", 1.0, -2.5)
		SignalBus.camera_shake_requested.emit(11.0 if phase == 2 else 14.0)
		SignalBus.boss_phase_changed.emit(phase)
		_spawn_boss_phase_vfx(COLOR_GOLD if phase == 2 else COLOR_DANGER)
		if hp > 0.0:
			for _i in range(crossed_phases):
				_shed_boss_fragments(1, true)
			_fire_bullet_ring(12, BULLET_SPEED_TRANSITION, 11.0, COLOR_GOLD if phase == 2 else COLOR_DANGER)


func _check_hp_fragment_shed() -> void:
	var ratio: float = hp / maxf(max_hp, 1.0)
	while _next_shed_ratio >= 0.099 and ratio <= _next_shed_ratio:
		_shed_boss_fragments(3, false)
		_next_shed_ratio -= 0.10


func _shed_boss_fragments(count: int, large: bool) -> void:
	if _fragments_container == null or not is_instance_valid(_fragments_container):
		_fragments_container = get_tree().get_first_node_in_group(&"fragments_container")
	if _fragments_container == null or not is_instance_valid(_fragments_container):
		return
	var palette: Array[int] = [GameState.CodeColor.RED, GameState.CodeColor.BLUE, GameState.CodeColor.PURPLE]
	var safe_half: Vector2 = GameState.ARENA_HALF_SIZE * (1.0 - _firewall_inset) - Vector2(68.0, 68.0)
	var base_ang: float = _shed_rng.randf() * TAU
	var colors: Array[int] = []
	if large:
		colors.append(palette[_shed_color_cursor % 3])
		_shed_color_cursor += 1
	else:
		colors = [GameState.CodeColor.RED, GameState.CodeColor.BLUE, GameState.CodeColor.PURPLE]

	for i in range(mini(count, colors.size())):
		var dir: Vector2
		if large and _player_ref != null and is_instance_valid(_player_ref):
			var to_p: Vector2 = _player_ref.global_position - global_position
			var aim_ang: float = to_p.angle() if to_p.length_squared() > 1.0 else base_ang
			dir = Vector2.from_angle(aim_ang + _shed_rng.randf_range(-0.9, 0.9))
		else:
			var ang: float = base_ang + TAU * float(i) / float(maxi(count, 1)) + _shed_rng.randf_range(-0.22, 0.22)
			dir = Vector2.from_angle(ang)
		var spawn_world: Vector2 = global_position + dir * (body_radius + 10.0)
		spawn_world.x = clampf(spawn_world.x, -safe_half.x, safe_half.x)
		spawn_world.y = clampf(spawn_world.y, -safe_half.y, safe_half.y)
		var frag: Node2D = FRAGMENT_SCENE.instantiate() as Node2D
		# Origin safety: position in container-local coordinates BEFORE add_child().
		if _fragments_container is Node2D:
			frag.position = (_fragments_container as Node2D).to_local(spawn_world)
		else:
			frag.position = spawn_world
		_fragments_container.add_child(frag)
		# Eject outward so fragments land ~200-290 px from Boss center (no free foot-bombing).
		var extra_dist: float = _shed_rng.randf_range(136.0, 226.0)
		frag.call(&"setup", colors[i], 5 if large else 1, dir, large, extra_dist, safe_half)


func _physics_process(delta: float) -> void:
	if is_dead or GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		velocity = Vector2.ZERO
		return

	_ensure_refs()

	# P3 防火墙收缩（平滑至 18%）
	if _firewall_active and _firewall_inset < FIREWALL_TARGET_INSET:
		_firewall_inset = minf(_firewall_inset + (FIREWALL_TARGET_INSET / FIREWALL_SHRINK_DURATION) * delta, FIREWALL_TARGET_INSET)
		SignalBus.boss_firewall_changed.emit(_firewall_inset)

	# 病毒标记结算（先清零再结算伤害，避免重入或重复结算）
	if _virus_active:
		_virus_timer -= delta
		if _virus_timer <= 0.0:
			var pop_dmg: float = _virus_damage
			_virus_active = false
			_virus_timer = 0.0
			_virus_damage = 0.0
			SignalBus.virus_exploded.emit(self, global_position, pop_dmg)
			_spawn_boss_vfx_burst(GameState.COLOR_PURPLE, 72.0)
			AudioManager.play_sfx(&"virus_pop", 0.92, -5.0)
			take_damage(pop_dmg, Vector2.ZERO, &"virus_pop")
			if is_dead:
				return

	# 受击闪白衰减
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_material != null:
			_flash_material.set_shader_parameter(&"flash_amount", 0.0)

	# 双层反向旋转
	var spin_mult: float = 1.0 if phase == 1 else (1.45 if phase == 2 else 2.0)
	_spin += delta * spin_mult
	outer_ring.rotation = _spin * 0.9
	inner_poly.rotation = -_spin * 1.35
	inner_line.rotation = -_spin * 1.35

	# 移动逻辑
	var safe_half: Vector2 = GameState.ARENA_HALF_SIZE * (1.0 - _firewall_inset) - Vector2(90.0, 90.0)
	var move_vel: Vector2 = Vector2.ZERO
	if _charge_state == 1:
		# 冲锋预警停顿
		_charge_timer -= delta
		if _charge_timer <= 0.0:
			_charge_state = 2
			_charge_timer = CHARGE_DURATION
			AudioManager.play_sfx(&"boss_laser_fire", 1.28, -5.5)
	elif _charge_state == 2:
		move_vel = _charge_dir * CHARGE_SPEED
		_charge_timer -= delta
		if _charge_timer <= 0.0:
			_charge_state = 0
			_attack_timer = 0.80 if phase == 2 else 0.60
	else:
		_patrol_time += delta
		var target_pos: Vector2 = Vector2(
			sin(_patrol_time * 0.55) * minf(340.0, safe_half.x * 0.7),
			-minf(220.0, safe_half.y * 0.55) + sin(_patrol_time * 1.1) * 75.0
		)
		var to_target: Vector2 = target_pos - global_position
		if to_target.length() > 16.0:
			move_vel = to_target.normalized() * minf(to_target.length() * 1.6, 130.0)

	velocity = move_vel + _knockback_velocity
	_knockback_velocity = _knockback_velocity.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	move_and_slide()

	# 防止冲锋卡出防火墙
	global_position.x = clampf(global_position.x, -safe_half.x, safe_half.x)
	global_position.y = clampf(global_position.y, -safe_half.y, safe_half.y)

	# 护卫小队定时召唤（P1/P2: 10s, P3: 7.5s）
	_escort_timer -= delta
	if _escort_timer <= 0.0:
		_escort_timer = 7.5 if phase == 3 else 10.0
		_summon_escorts()

	# P3 螺旋连发补弹
	if _spiral_followup_pending:
		_spiral_followup_timer -= delta
		if _spiral_followup_timer <= 0.0:
			_spiral_followup_pending = false
			_ring_angle += 0.31
			_fire_bullet_ring(12, BULLET_SPEED_P3, 11.0, COLOR_GOLD)

	# 主技能循环
	if _charge_state == 0:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_execute_phase_attack()

	queue_redraw()


func _execute_phase_attack() -> void:
	match phase:
		1:
			_fire_bullet_ring(12, BULLET_SPEED_P1, 11.0, COLOR_PLATINUM)
			_ring_angle += 0.28
			_attack_timer = 1.55
		2:
			var step: int = _pattern_step % 3
			_pattern_step += 1
			if step == 0:
				_fire_crossing_lasers()
				_attack_timer = 1.60
			elif step == 1:
				_start_telegraphed_charge()
			else:
				_fire_bullet_ring(14, BULLET_SPEED_P1, 11.0, COLOR_GOLD)
				_ring_angle += 0.26
				_attack_timer = 1.25
		_:
			var step3: int = _pattern_step % 3
			_pattern_step += 1
			if step3 == 0:
				_fire_bullet_ring(12, BULLET_SPEED_P3, 12.0, COLOR_PLATINUM)
				_spiral_followup_pending = true
				_spiral_followup_timer = 0.34
				_attack_timer = 1.32
			elif step3 == 1:
				_fire_crossing_lasers()
				_attack_timer = 1.48
			else:
				_start_telegraphed_charge()


func _fire_bullet_ring(count: int, speed: float, dmg: float, color: Color) -> void:
	if _projectiles_container == null or not is_instance_valid(_projectiles_container):
		return
	for i in range(count):
		var ang: float = _ring_angle + TAU * float(i) / float(count)
		var dir: Vector2 = Vector2.from_angle(ang)
		var spawn_pos: Vector2 = global_position + dir * 56.0
		var bullet: Node2D = ENEMY_BULLET_SCENE.instantiate() as Node2D
		# 强制原点安全：先定位再 add_child()，EnemyBullet 默认关闭 monitoring
		if _projectiles_container is Node2D:
			bullet.position = (_projectiles_container as Node2D).to_local(spawn_pos)
		else:
			bullet.position = spawn_pos
		_projectiles_container.add_child(bullet)
		bullet.call(&"setup", dir, speed, dmg, color)
	AudioManager.play_sfx(&"shoot_blue", 0.62, -9.5)


func _fire_crossing_lasers() -> void:
	if _projectiles_container == null or not is_instance_valid(_projectiles_container):
		return
	var target_pos: Vector2 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector2.ZERO
	var base_ang: float = randf() * TAU
	var angles: Array[float] = [base_ang, base_ang + PI / 3.0, base_ang - PI / 3.0]
	var hazard: Node2D = BOSS_LASER_SCENE.instantiate() as Node2D
	# 强制原点安全：先定位到玩家当前位置再 add_child()
	if _projectiles_container is Node2D:
		hazard.position = (_projectiles_container as Node2D).to_local(target_pos)
	else:
		hazard.position = target_pos
	_projectiles_container.add_child(hazard)
	hazard.call(&"setup", angles, 1.0, 0.45, 16.0)


func _start_telegraphed_charge() -> void:
	var target_pos: Vector2 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector2.ZERO
	var diff: Vector2 = target_pos - global_position
	_charge_dir = diff.normalized() if diff.length_squared() > 0.001 else Vector2.DOWN
	_charge_state = 1
	_charge_timer = CHARGE_TELEGRAPH_TIME
	AudioManager.play_sfx(&"boss_laser_warn", 0.85, -4.5)


func _summon_escorts() -> void:
	if _spawner_ref == null or not is_instance_valid(_spawner_ref):
		_spawner_ref = get_tree().get_first_node_in_group(&"spawner")
	if _spawner_ref != null and _spawner_ref.has_method(&"spawn_escort_squad"):
		var safe_half: Vector2 = GameState.ARENA_HALF_SIZE * (1.0 - _firewall_inset) - Vector2(48.0, 48.0)
		_spawner_ref.call(&"spawn_escort_squad", safe_half)


func _ensure_refs() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	if _spawner_ref == null or not is_instance_valid(_spawner_ref):
		_spawner_ref = get_tree().get_first_node_in_group(&"spawner")
	if _projectiles_container == null or not is_instance_valid(_projectiles_container):
		_projectiles_container = get_tree().get_first_node_in_group(&"projectiles_container")
	if _vfx_container == null or not is_instance_valid(_vfx_container):
		_vfx_container = get_tree().get_first_node_in_group(&"vfx_container")
	if _fragments_container == null or not is_instance_valid(_fragments_container):
		_fragments_container = get_tree().get_first_node_in_group(&"fragments_container")


func _spawn_boss_phase_vfx(color: Color) -> void:
	if _vfx_container == null or not is_instance_valid(_vfx_container):
		return
	var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
	if _vfx_container is Node2D:
		vfx.position = (_vfx_container as Node2D).to_local(global_position)
	else:
		vfx.position = global_position
	_vfx_container.add_child(vfx)
	vfx.call(&"setup_boss_phase", color)


func _spawn_boss_vfx_burst(color: Color, radius: float, offset: Vector2 = Vector2.ZERO) -> void:
	if _vfx_container == null or not is_instance_valid(_vfx_container):
		return
	var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
	var world_p: Vector2 = global_position + offset
	if _vfx_container is Node2D:
		vfx.position = (_vfx_container as Node2D).to_local(world_p)
	else:
		vfx.position = world_p
	_vfx_container.add_child(vfx)
	vfx.call(&"setup", radius, color, 4)


func _die_boss() -> void:
	if is_dead:
		return
	is_dead = true
	_virus_active = false
	_virus_timer = 0.0
	_virus_damage = 0.0
	GameState.is_victory = true
	velocity = Vector2.ZERO
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)
	SignalBus.boss_hp_changed.emit(0.0, max_hp, phase)
	SignalBus.enemy_killed.emit(self, GameState.CodeColor.WHITE, &"boss")

	# 清除场上全部护卫、敌方弹幕与激光危险区，重置防火墙
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(node) and node != self:
			node.queue_free()
	for bnode in get_tree().get_nodes_in_group(&"enemy_bullets"):
		if is_instance_valid(bnode):
			bnode.queue_free()
	for hnode in get_tree().get_nodes_in_group(&"boss_hazards"):
		if is_instance_valid(hnode):
			hnode.queue_free()
	SignalBus.boss_firewall_changed.emit(0.0)

	# 隐藏 Boss 本体并播放 0.6s 真实时间慢动作与多段连锁爆破演出
	visible = false
	AudioManager.play_sfx(&"victory", 1.0, -2.0)
	SignalBus.camera_shake_requested.emit(16.0)
	_spawn_boss_phase_vfx(COLOR_GOLD)
	_spawn_boss_vfx_burst(COLOR_PLATINUM, 150.0, Vector2.ZERO)

	Engine.time_scale = 0.22
	var death_epoch: int = GameState.spawn_epoch
	var offsets: Array[Vector2] = [
		Vector2(-52.0, -28.0),
		Vector2(48.0, -34.0),
		Vector2(-38.0, 44.0),
		Vector2(56.0, 26.0),
	]
	var colors: Array[Color] = [COLOR_GOLD, GameState.COLOR_RED, GameState.COLOR_BLUE, GameState.COLOR_PURPLE]
	for i in range(offsets.size()):
		var delay_real: float = 0.1 + float(i) * 0.11
		var off: Vector2 = offsets[i]
		var col: Color = colors[i]
		var t: SceneTreeTimer = get_tree().create_timer(delay_real, true, false, true)
		t.timeout.connect(func() -> void:
			if GameState.spawn_epoch != death_epoch or not is_instance_valid(self) or not is_inside_tree():
				return
			_spawn_boss_vfx_burst(col, 115.0, off)
			AudioManager.play_chain_explosion(i + 2)
		)

	var end_timer: SceneTreeTimer = get_tree().create_timer(0.6, true, false, true)
	end_timer.timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		if GameState.spawn_epoch != death_epoch:
			return
		SignalBus.boss_defeated.emit()
		SignalBus.game_victory.emit()
		if is_instance_valid(self):
			queue_free()
	)


func _draw() -> void:
	if is_dead:
		return

	# 核心能量脉冲
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	var core_col: Color = COLOR_PLATINUM if phase == 1 else (COLOR_GOLD if phase == 2 else COLOR_DANGER)
	Scope.reticle(self, Vector2.ZERO, 16.0 + pulse * 6.0, core_col, pulse * 0.5)
	draw_arc(Vector2.ZERO, 86.0 + pulse * 4.0, 0.0, TAU, 48, Color(core_col.r, core_col.g, core_col.b, 0.25), 2.0, true)

	# 病毒标记提示
	if _virus_active:
		draw_arc(Vector2.ZERO, 96.0, 0.0, TAU, 36, Color(Scope.VIOLET, 0.65), 3.0, true)

	# 冲锋红线预警（0.85s）
	if _charge_state == 1:
		var line_len: float = 520.0
		var d: float = 48.0
		var col: Color = Color(Scope.RED, 0.9)
		while d < line_len:
			draw_line(_charge_dir * d, _charge_dir * minf(d + 22.0, line_len), col, 5.0, true)
			d += 38.0
