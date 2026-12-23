extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

var owner_player: Node2D = null
var direction: Vector2 = Vector2.RIGHT
var out_speed: float = 960.0
var return_speed: float = 1040.0
var max_distance: float = 400.0
var damage: float = 30.0
var blade_radius: float = 22.0
var whirlwind_radius: float = 145.0
var whirlwind_damage: float = 32.0
var lifesteal_enhanced: bool = true

var _returning: bool = false
var _traveled: float = 0.0
var _spin: float = 0.0
var _hit_out_ids: Dictionary = {}
var _hit_ret_ids: Dictionary = {}
var _life_timer: float = 3.0


func setup(p_player: Node2D, p_dir: Vector2, p_damage: float, p_lifesteal: bool = true) -> void:
	owner_player = p_player
	direction = p_dir.normalized() if p_dir.length_squared() > 0.001 else Vector2.RIGHT
	damage = p_damage
	lifesteal_enhanced = p_lifesteal
	queue_redraw()


func _process(delta: float) -> void:
	if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		queue_free()
		return

	_life_timer -= delta
	if _life_timer <= 0.0:
		queue_free()
		return

	_spin += delta * 24.0
	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos

	if not _returning:
		var step: float = out_speed * delta
		next_pos = prev_pos + direction * step
		_traveled += step
		if _traveled >= max_distance:
			_returning = true
	else:
		if owner_player == null or not is_instance_valid(owner_player):
			queue_free()
			return
		var to_owner: Vector2 = owner_player.global_position - prev_pos
		var dist: float = to_owner.length()
		if dist <= 32.0:
			_trigger_return_whirlwind()
			queue_free()
			return
		direction = to_owner / dist
		next_pos = prev_pos + direction * minf(return_speed * delta, dist)

	# 扫掠穿透检测（往返各自只对同一敌人伤害 1 次）
	var seg: Vector2 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()
	var hit_map: Dictionary = _hit_ret_ids if _returning else _hit_out_ids
	if seg_len_sq > 0.0001:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			var enemy: Node2D = node as Node2D
			if bool(enemy.get("is_dead")):
				continue
			var eid: int = enemy.get_instance_id()
			if hit_map.has(eid):
				continue
			var rel: Vector2 = enemy.global_position - prev_pos
			var t: float = clampf(rel.dot(seg) / seg_len_sq, 0.0, 1.0)
			var closest: Vector2 = prev_pos + seg * t
			var hit_r: float = blade_radius + float(enemy.get("body_radius"))
			if closest.distance_squared_to(enemy.global_position) <= hit_r * hit_r:
				hit_map[eid] = true
				if enemy.has_method(&"take_damage"):
					enemy.call(&"take_damage", damage, direction * 180.0, &"shadow_blade")

		# 飞行途中劈斩消除光刃碰触到的敌方普通弹幕
		var vfx_c: Node = get_tree().get_first_node_in_group(&"vfx_container")
		for bnode in get_tree().get_nodes_in_group(&"enemy_bullets"):
			if not is_instance_valid(bnode) or not (bnode is Node2D):
				continue
			var bullet: Node2D = bnode as Node2D
			var brel: Vector2 = bullet.global_position - prev_pos
			var bt: float = clampf(brel.dot(seg) / seg_len_sq, 0.0, 1.0)
			var bclosest: Vector2 = prev_pos + seg * bt
			if bclosest.distance_squared_to(bullet.global_position) <= (blade_radius + 8.0) * (blade_radius + 8.0):
				if vfx_c != null:
					var sp: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
					vfx_c.add_child(sp)
					sp.global_position = bullet.global_position
					sp.call(&"setup_death_burst", Color("#FF2E88"), 14.0)
				bullet.queue_free()

	global_position = next_pos
	queue_redraw()


func _trigger_return_whirlwind() -> void:
	if owner_player == null or not is_instance_valid(owner_player):
		return
	var origin: Vector2 = owner_player.global_position
	var rad_sq: float = whirlwind_radius * whirlwind_radius
	var hits: int = 0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var diff: Vector2 = enemy.global_position - origin
		if diff.length_squared() <= rad_sq:
			hits += 1
			var kb_dir: Vector2 = diff.normalized() if diff.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", whirlwind_damage, kb_dir * 260.0, &"shadow_whirlwind")

	# 吸血强化：旋风命中敌人即可回复生命
	if lifesteal_enhanced and hits > 0 and owner_player.has_method(&"heal"):
		var heal_amt: float = minf(float(hits) * 1.0, 4.0)
		owner_player.call(&"heal", heal_amt)

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	# 归位吸血刀阵消除 145px 内所有敌方普通弹幕
	for bnode in get_tree().get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(bnode) or not (bnode is Node2D):
			continue
		var bullet: Node2D = bnode as Node2D
		if bullet.global_position.distance_squared_to(origin) <= rad_sq:
			if vfx_container != null:
				var bsp: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
				vfx_container.add_child(bsp)
				bsp.global_position = bullet.global_position
				bsp.call(&"setup_death_burst", GameState.COLOR_RED, 15.0)
			bullet.queue_free()

	if vfx_container != null:
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		vfx_container.add_child(vfx)
		vfx.global_position = origin
		vfx.call(&"setup_shockwave", whirlwind_radius, Color("#FF2E88") if not _returning else Color("#00E5FF"))
		var red_ring: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		vfx_container.add_child(red_ring)
		red_ring.global_position = origin
		red_ring.call(&"setup_shockwave", whirlwind_radius * 0.78, GameState.COLOR_RED)
	AudioManager.play_sfx(&"shoot_red", randf_range(1.15, 1.38), -6.5)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, _spin, Vector2.ONE)
	var red_hdr: Color = Color(Scope.RED, 0.95)
	var blue_hdr: Color = Color(Scope.CYAN, 0.95)
	draw_arc(Vector2.ZERO, blade_radius, 0.0, PI * 0.85, 16, red_hdr, 5.5, true)
	draw_arc(Vector2.ZERO, blade_radius, PI, PI * 1.85, 16, blue_hdr, 5.5, true)
	draw_arc(Vector2.ZERO, blade_radius * 0.58, 0.0, TAU, 16, Color(Scope.WHITE, 0.48), 1.8, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
