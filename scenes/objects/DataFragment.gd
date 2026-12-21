extends Area2D

const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")

# 严格保留 M1 调优基线
const PICKUP_RADIUS: float = 75.0
const GUARD_DURATION: float = 0.4
const LIFETIME_TOTAL: float = 18.0
const BLINK_WINDOW: float = 3.0
const EXPLOSION_RADIUS: float = 115.0
const EXPLOSION_DAMAGE: float = 50.0
const CHAIN_RADIUS: float = 160.0
const CHAIN_DELAY: float = 0.08
const PUSH_RADIUS: float = 165.0
const PUSH_DISTANCE: float = 92.0
const KNOCKBACK_FORCE: float = 240.0

var color_type: int = GameState.CodeColor.RED
var value: int = 1
var is_large: bool = false

var is_ejecting: bool = false
var is_pickup_locked: bool = true
var is_being_absorbed: bool = false
var is_detonating: bool = false
var is_primed: bool = false
var is_targeted: bool = false

var _guard_timer: float = GUARD_DURATION
var _life_timer: float = LIFETIME_TOTAL
var _pulse_time: float = 0.0
var _prime_origin_global: Vector2 = Vector2.ZERO
var _active_tween: Tween = null
var _player_ref: Node2D = null
var _vfx_container: Node = null


func _ready() -> void:
	add_to_group(&"fragments")
	collision_layer = 32 # layer 6: fragments
	collision_mask = 0
	monitoring = false
	monitorable = true
	_pulse_time = randf() * TAU
	_life_timer = LIFETIME_TOTAL + GameState.get_fragment_lifetime_bonus()
	_resolve_refs()


func _resolve_refs() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group(&"player") as Node2D
	if _vfx_container == null or not is_instance_valid(_vfx_container):
		_vfx_container = get_tree().get_first_node_in_group(&"vfx_container")
		if _vfx_container == null:
			_vfx_container = get_parent()


func setup(p_color_type: int, p_value: int, eject_dir: Vector2, p_is_large: bool = false) -> void:
	color_type = p_color_type
	value = p_value
	is_large = p_is_large
	is_ejecting = true
	is_pickup_locked = true
	_guard_timer = GUARD_DURATION
	_life_timer = LIFETIME_TOTAL + GameState.get_fragment_lifetime_bonus()

	var dir: Vector2 = eject_dir.normalized() if eject_dir.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
	var dist: float = randf_range(38.0, 62.0)
	var target_pos: Vector2 = _clamp_to_arena(global_position + dir * dist)

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween.set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "global_position", target_pos, 0.22)
	_active_tween.finished.connect(func() -> void:
		is_ejecting = false
		_guard_timer = GUARD_DURATION
	)
	queue_redraw()


func set_targeted(active: bool) -> void:
	if is_targeted != active:
		is_targeted = active
		queue_redraw()


func can_be_detonated() -> bool:
	return not is_detonating and not is_primed and not is_being_absorbed


func mark_primed(origin_global: Vector2) -> void:
	if is_detonating or is_being_absorbed:
		return
	is_primed = true
	_prime_origin_global = origin_global
	queue_redraw()


func push_away_from(origin: Vector2, distance: float = PUSH_DISTANCE) -> void:
	if is_detonating or is_being_absorbed:
		return
	var delta_vec: Vector2 = global_position - origin
	var dir: Vector2 = delta_vec.normalized() if delta_vec.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
	var push_rad: float = PUSH_RADIUS * GameState.get_explosion_radius_mult()
	var falloff: float = clampf(1.0 - delta_vec.length() / (push_rad + 20.0), 0.35, 1.0)
	var target_pos: Vector2 = _clamp_to_arena(global_position + dir * distance * falloff)

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	is_ejecting = false
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_QUAD)
	_active_tween.set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "global_position", target_pos, 0.24)


func _get_effective_pickup_radius() -> float:
	if GameState.has_magnetic_filter():
		# M2.5: 满阶后对所有颜色碎片均提供 +40% 拾取半径加成
		if GameState.current_tier >= 2:
			return PICKUP_RADIUS * 1.4
		elif GameState.is_color_in_active_form(color_type):
			return PICKUP_RADIUS * 2.0
	return PICKUP_RADIUS


func _process(delta: float) -> void:
	_pulse_time += delta * 5.0

	if GameState.is_intermission or GameState.is_victory:
		queue_redraw()
		return

	if is_detonating or is_being_absorbed:
		queue_redraw()
		return

	# 落地后 0.4s 防误吃保护窗
	if not is_ejecting and is_pickup_locked:
		_guard_timer -= delta
		if _guard_timer <= 0.0:
			is_pickup_locked = false

	# 存活倒计时（受 P07 缓存延长器加成）
	_life_timer -= delta
	if _life_timer <= 0.0:
		queue_free()
		return

	# 吞噬拾取（75px 基线；P08 同色翻倍至 150px）
	if not is_ejecting and not is_pickup_locked and not is_primed:
		_resolve_refs()
		if _player_ref != null and is_instance_valid(_player_ref) and not GameState.is_game_over:
			var eff_rad: float = _get_effective_pickup_radius()
			if global_position.distance_squared_to(_player_ref.global_position) <= eff_rad * eff_rad:
				_start_absorb(_player_ref)
				return

	queue_redraw()


func _start_absorb(target_player: Node2D) -> void:
	if is_being_absorbed or is_detonating or is_primed:
		return
	is_being_absorbed = true
	is_targeted = false
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var start_pos: Vector2 = global_position
	var side_dir: Vector2 = Vector2.RIGHT.rotated(randf() * TAU)
	var mid_diff: Vector2 = target_player.global_position - start_pos
	var perp: Vector2 = Vector2(-mid_diff.y, mid_diff.x).normalized()
	if perp.length_squared() < 0.001:
		perp = side_dir
	var curve_sign: float = -1.0 if randf() < 0.5 else 1.0
	var control_offset: Vector2 = perp * curve_sign * randf_range(26.0, 46.0)

	var tween: Tween = create_tween()
	_active_tween = tween
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_method(func(t: float) -> void:
		if not is_instance_valid(self):
			return
		var end_pos: Vector2 = start_pos
		if target_player != null and is_instance_valid(target_player):
			end_pos = target_player.global_position
		var p0: Vector2 = start_pos
		var p1: Vector2 = start_pos.lerp(end_pos, 0.5) + control_offset
		var p2: Vector2 = end_pos
		var omt: float = 1.0 - t
		global_position = omt * omt * p0 + 2.0 * omt * t * p1 + t * t * p2
		scale = Vector2.ONE * lerpf(1.0, 0.35, t)
	, 0.0, 1.0, 0.18)
	var absorb_epoch: int = GameState.spawn_epoch
	tween.finished.connect(func() -> void:
		if not is_instance_valid(self) or is_detonating or not is_inside_tree() or is_queued_for_deletion():
			return
		if GameState.spawn_epoch != absorb_epoch or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
			queue_free()
			return
		AudioManager.play_sfx(&"pickup", randf_range(0.95, 1.12), -7.0)
		SignalBus.fragment_absorbed.emit(color_type, value)
		queue_free()
	)


static func find_chain_neighbors(origin_frag: Node2D, all_frags: Array[Node], eff_chain_radius: float) -> Array[Node2D]:
	var result: Array[Node2D] = []
	if origin_frag == null or not is_instance_valid(origin_frag):
		return result
	var origin_pos: Vector2 = origin_frag.global_position
	var origin_color: int = int(origin_frag.get("color_type"))
	var chain_rad_sq: float = eff_chain_radius * eff_chain_radius
	for node in all_frags:
		if not is_instance_valid(node) or node == origin_frag or not (node is Node2D):
			continue
		if not node.has_method(&"can_be_detonated"):
			continue
		var other: Node2D = node as Node2D
		if int(other.get("color_type")) != origin_color:
			continue
		if other.global_position.distance_squared_to(origin_pos) <= chain_rad_sq and bool(other.call(&"can_be_detonated")):
			result.append(other)
	result.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return a.global_position.distance_squared_to(origin_pos) < b.global_position.distance_squared_to(origin_pos)
	)
	return result


func trigger_detonation(chain_state: Dictionary) -> void:
	if is_detonating or is_being_absorbed:
		return
	if GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
		return
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var tree_ref: SceneTree = get_tree()
	if tree_ref == null or tree_ref.paused:
		return

	is_detonating = true
	is_targeted = false
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var current_count: int = int(chain_state.get("count", 0)) + 1
	chain_state["count"] = current_count
	if not chain_state.has("chain_id") or int(chain_state.get("chain_id", 0)) <= 0:
		chain_state["chain_id"] = GameState.allocate_detonation_chain_id()
	var chain_id: int = int(chain_state["chain_id"])

	var explosion_origin: Vector2 = global_position
	var base_col: Color = GameState.get_color(color_type)
	_resolve_refs()

	# 计算补丁与大碎片加成（无补丁时严格等于 M1：115px / 50 伤 / 160px 连锁）
	var large_mult: float = 1.4 if is_large else 1.0
	var eff_radius: float = EXPLOSION_RADIUS * GameState.get_explosion_radius_mult() * large_mult
	var chain_dmg_mult: float = 1.0 + float(maxi(current_count - 1, 0)) * GameState.get_chain_damage_step()
	var eff_damage: float = EXPLOSION_DAMAGE * GameState.get_explosion_damage_mult() * chain_dmg_mult
	var eff_chain_radius: float = GameState.get_effective_chain_radius()
	var eff_push_radius: float = PUSH_RADIUS * GameState.get_explosion_radius_mult() * large_mult

	# 1. AOE 伤害与击退（保持伤害先于爆炸信号的原结算顺序，仅标注独立起爆链 ID）
	var prev_chain_id: int = GameState.active_explosion_chain_id
	GameState.active_explosion_chain_id = chain_id
	var enemies: Array[Node] = get_tree().get_nodes_in_group(&"enemies")
	var dmg_rad_sq: float = eff_radius * eff_radius
	for node in enemies:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if enemy.global_position.distance_squared_to(explosion_origin) <= dmg_rad_sq:
			var kb_dir: Vector2 = (enemy.global_position - explosion_origin).normalized()
			if kb_dir.length_squared() < 0.001:
				kb_dir = Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", eff_damage, kb_dir * KNOCKBACK_FORCE, &"explosion")

	# 2. P03 碎片回收脚本：单次连锁 >= 4 颗时恢复 3 HP（每次连锁仅触发一次）
	if current_count >= 4 and not bool(chain_state.get("healed_p03", false)):
		var heal_amt: float = GameState.get_chain_heal_amount()
		if heal_amt > 0.0 and _player_ref != null and is_instance_valid(_player_ref) and _player_ref.has_method(&"heal"):
			chain_state["healed_p03"] = true
			_player_ref.call(&"heal", heal_amt)
			if _vfx_container != null and is_instance_valid(_vfx_container):
				var txt: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
				_vfx_container.add_child(txt)
				txt.global_position = _player_ref.global_position + Vector2(0.0, -30.0)
				txt.call(&"setup_floating_text", "+%d HP" % int(roundf(heal_amt)), Color("#7BFFB2"), 0.75)

	# 3. 爆炸光环特效 + 升调音效 + 信号
	if _vfx_container != null and is_instance_valid(_vfx_container):
		var vfx: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		_vfx_container.add_child(vfx)
		vfx.global_position = explosion_origin
		vfx.call(&"setup", eff_radius, base_col, current_count)

	AudioManager.play_chain_explosion(current_count)
	SignalBus.fragment_chain_exploded.emit(current_count, explosion_origin)
	GameState.active_explosion_chain_id = prev_chain_id

	# 4. >= 4 连爆微震屏与短暂顿帧
	if current_count >= 4:
		var shake: float = minf(5.5 + float(current_count) * 0.8, 13.0)
		SignalBus.camera_shake_requested.emit(shake)
	if current_count == 4 or current_count == 8:
		SignalBus.hitstop_requested.emit(0.03, 0.08)

	# 5. 收集同色邻居（复用共享只读筛选/排序）& 推开异色碎片（免疫爆炸）
	var all_frags: Array[Node] = get_tree().get_nodes_in_group(&"fragments")
	var push_rad_sq: float = eff_push_radius * eff_push_radius
	var same_color_neighbors: Array[Node2D] = find_chain_neighbors(self, all_frags, eff_chain_radius)

	for node in all_frags:
		if not is_instance_valid(node) or node == self:
			continue
		if not node.has_method(&"can_be_detonated"):
			continue
		var other: Node2D = node as Node2D
		var dist_sq: float = other.global_position.distance_squared_to(explosion_origin)
		if int(other.get("color_type")) != color_type and dist_sq <= push_rad_sq:
			other.call(&"push_away_from", explosion_origin, PUSH_DISTANCE)

	queue_redraw()

	if same_color_neighbors.is_empty():
		queue_free()
		return

	for neighbor in same_color_neighbors:
		if is_instance_valid(neighbor) and neighbor.has_method(&"mark_primed"):
			neighbor.call(&"mark_primed", explosion_origin)

	var start_epoch: int = GameState.spawn_epoch
	var start_scene: Node = tree_ref.current_scene
	for neighbor in same_color_neighbors:
		if not is_inside_tree() or is_queued_for_deletion():
			return
		if get_tree() != tree_ref or tree_ref.current_scene != start_scene:
			return
		if GameState.spawn_epoch != start_epoch or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
			return
		await tree_ref.create_timer(CHAIN_DELAY, false).timeout
		if not is_inside_tree() or is_queued_for_deletion():
			return
		if get_tree() != tree_ref or tree_ref.current_scene != start_scene or tree_ref.paused:
			return
		if GameState.spawn_epoch != start_epoch or GameState.is_intermission or GameState.is_game_over or GameState.is_victory:
			return
		if is_instance_valid(neighbor) and neighbor.is_inside_tree() and not neighbor.is_queued_for_deletion() and not bool(neighbor.get("is_detonating")) and not bool(neighbor.get("is_being_absorbed")):
			neighbor.call(&"trigger_detonation", chain_state)

	queue_free()


func _clamp_to_arena(pos: Vector2) -> Vector2:
	var half: Vector2 = GameState.ARENA_HALF_SIZE - Vector2(36.0, 36.0)
	return Vector2(clampf(pos.x, -half.x, half.x), clampf(pos.y, -half.y, half.y))


func _draw() -> void:
	if is_detonating:
		return

	var alpha: float = 1.0
	if _life_timer <= BLINK_WINDOW and not is_being_absorbed and not is_primed:
		var freq: float = lerpf(16.0, 36.0, 1.0 - _life_timer / BLINK_WINDOW)
		alpha = 0.25 if sin(_life_timer * freq) < 0.0 else 1.0

	var size_mult: float = 1.45 if is_large else 1.0
	var base_col: Color = GameState.get_color(color_type)
	var boost: float = 1.0 if is_pickup_locked else 1.75
	if is_primed:
		boost = 2.4
	var draw_col: Color = Color(base_col.r * boost, base_col.g * boost, base_col.b * boost, alpha)
	var fill_col: Color = Color(base_col.r, base_col.g, base_col.b, alpha * (0.28 if is_pickup_locked else 0.58))

	if is_primed:
		var local_orig: Vector2 = to_local(_prime_origin_global)
		draw_line(local_orig, Vector2.ZERO, Color(draw_col.r, draw_col.g, draw_col.b, 0.85), 2.5, true)
		draw_arc(Vector2.ZERO, 15.0 * size_mult + sin(_pulse_time * 4.0) * 2.5, 0.0, TAU, 16, draw_col, 2.0, true)

	if is_large:
		draw_arc(Vector2.ZERO, 15.5, 0.0, TAU, 24, Color(2.0, 2.0, 2.0, 0.78 * alpha), 1.8, true)

	if is_targeted and not is_primed:
		var r_t: float = 15.5 * size_mult + sin(_pulse_time * 1.8) * 2.0
		var c: float = 5.5
		var tc: Color = Color(2.0, 2.0, 2.0, 0.92)
		draw_polyline(PackedVector2Array([Vector2(-r_t, -r_t + c), Vector2(-r_t, -r_t), Vector2(-r_t + c, -r_t)]), tc, 1.8, true)
		draw_polyline(PackedVector2Array([Vector2(r_t - c, -r_t), Vector2(r_t, -r_t), Vector2(r_t, -r_t + c)]), tc, 1.8, true)
		draw_polyline(PackedVector2Array([Vector2(r_t, r_t - c), Vector2(r_t, r_t), Vector2(r_t - c, r_t)]), tc, 1.8, true)
		draw_polyline(PackedVector2Array([Vector2(-r_t + c, r_t), Vector2(-r_t, r_t), Vector2(-r_t, r_t - c)]), tc, 1.8, true)

	if is_pickup_locked and not is_being_absorbed:
		draw_arc(Vector2.ZERO, 12.5 * size_mult, 0.0, TAU, 16, Color(0.95, 0.95, 1.0, 0.35 * alpha), 1.1, true)

	var pulse: float = (1.0 + sin(_pulse_time) * 0.09) * size_mult
	match color_type:
		GameState.CodeColor.RED:
			var s: float = 7.2 * pulse
			var pts_fill: PackedVector2Array = PackedVector2Array([
				Vector2(-s, -s * 0.5),
				Vector2(-s * 0.5, -s),
				Vector2(s * 0.5, -s),
				Vector2(s, -s * 0.5),
				Vector2(s, s * 0.5),
				Vector2(s * 0.5, s),
				Vector2(-s * 0.5, s),
				Vector2(-s, s * 0.5),
			])
			var pts_line: PackedVector2Array = pts_fill.duplicate()
			pts_line.append(pts_fill[0])
			draw_colored_polygon(pts_fill, fill_col)
			draw_polyline(pts_line, draw_col, 2.0, true)
			draw_circle(Vector2.ZERO, 2.4 * pulse, Color(2.0, 1.6, 1.6, alpha))

		GameState.CodeColor.BLUE:
			var r: float = 9.0 * pulse
			var pts_b_fill: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, -r),
				Vector2(r * 0.72, 0.0),
				Vector2(0.0, r),
				Vector2(-r * 0.72, 0.0),
			])
			var pts_b_line: PackedVector2Array = pts_b_fill.duplicate()
			pts_b_line.append(pts_b_fill[0])
			draw_colored_polygon(pts_b_fill, fill_col)
			draw_polyline(pts_b_line, draw_col, 2.0, true)
			draw_circle(Vector2.ZERO, 2.2 * pulse, Color(1.7, 2.1, 2.2, alpha))

		_:
			# 紫系：发光锯齿晶簇
			var rh: float = 8.8 * pulse
			var pts_p_fill: PackedVector2Array = PackedVector2Array()
			for i in range(6):
				var ang: float = TAU * float(i) / 6.0
				pts_p_fill.append(Vector2.from_angle(ang) * rh)
			var pts_p_line: PackedVector2Array = pts_p_fill.duplicate()
			pts_p_line.append(pts_p_fill[0])
			draw_colored_polygon(pts_p_fill, fill_col)
			draw_polyline(pts_p_line, draw_col, 2.0, true)
			draw_circle(Vector2.ZERO, 2.5 * pulse, Color(2.1, 1.5, 2.4, alpha))
