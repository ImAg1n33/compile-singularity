extends CharacterBody2D

const HIT_FLASH_SHADER: Shader = preload("res://assets/shaders/hit_flash.gdshader")
const EXPLOSION_VFX_SCENE: PackedScene = preload("res://scenes/objects/ExplosionVFX.tscn")
const OVERLOAD_MISSILE_SCENE: PackedScene = preload("res://scenes/objects/OverloadVirusMissile.tscn")
const DATA_FRAGMENT_SCRIPT: GDScript = preload("res://scenes/objects/DataFragment.gd")

# 严格保留 M1 调优基线
const BASE_MOVE_SPEED: float = 260.0
const BASE_MAX_HP: float = 100.0
const PICKUP_RADIUS: float = 75.0
const DETONATE_SEARCH_RADIUS: float = 320.0
const DETONATE_COOLDOWN: float = 0.8
const EVOLVE_KNOCKBACK_RADIUS: float = 160.0
const EVOLVE_KNOCKBACK_FORCE: float = 420.0
const INVULN_DURATION: float = 0.6
const HURT_KNOCKBACK_RADIUS: float = 80.0
const HURT_KNOCKBACK_FORCE: float = 260.0

const MAX_OVERLOAD_SHIELD: float = 20.0
const SHIELD_DECAY_DELAY: float = 4.0
const SHIELD_DECAY_RATE: float = 2.0
const THORNS_DAMAGE: float = 24.0
const AFTERIMAGE_INTERVAL: float = 0.06
const SINGULARITY_BLAST_RADIUS: float = 280.0
const SINGULARITY_BLAST_DAMAGE: float = 80.0
const SINGULARITY_OVERCLOCK_DURATION: float = 6.0
const OVERLOAD_MISSILE_DAMAGE: float = 22.0

var max_hp: float = BASE_MAX_HP
var hp: float = BASE_MAX_HP
var overload_shield: float = 0.0
var aegis_ready: bool = false
var current_move_speed: float = BASE_MOVE_SPEED
var current_form: EvolutionFormData = null

var _detonate_cd_timer: float = 0.0
var _detonate_input_lock_timer: float = 0.0
var _invuln_timer: float = 0.0
var _flash_timer: float = 0.0
var _flash_material: ShaderMaterial = null
var _targeted_fragment: Node2D = null
var _preview_neighbors: Array[Node2D] = []
var _preview_refresh_timer: float = 0.0
var _chain_preview_drawer: Node2D = null
var _facing_angle: float = 0.0
var _ring_spin: float = 0.0
var _shield_no_gain_timer: float = 0.0
var _blue_haste_buff_timer: float = 0.0
var _singularity_overclock_timer: float = 0.0
var _afterimage_timer: float = 0.0
var _pending_intermission_evolve_fx: bool = false
var _pending_evolve_fx_color: Color = Color.WHITE

@onready var visual_root: Node2D = $VisualRoot
@onready var outer_line: Line2D = $VisualRoot/OuterLine
@onready var core_line: Line2D = $VisualRoot/CoreLine
@onready var core_fill: Polygon2D = $VisualRoot/CoreFill
@onready var weapon_mount: Node2D = $WeaponMount
@onready var hurtbox: Area2D = $Hurtbox


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2 # layer 2: player
	collision_mask = 1  # layer 1: walls

	_flash_material = ShaderMaterial.new()
	_flash_material.shader = HIT_FLASH_SHADER
	_flash_material.set_shader_parameter(&"flash_amount", 0.0)
	visual_root.material = _flash_material
	outer_line.use_parent_material = true
	core_line.use_parent_material = true
	core_fill.use_parent_material = true

	_chain_preview_drawer = Node2D.new()
	_chain_preview_drawer.name = "ChainPreviewDrawer"
	_chain_preview_drawer.top_level = true
	_chain_preview_drawer.z_index = -4
	_chain_preview_drawer.draw.connect(_on_draw_chain_preview)
	add_child(_chain_preview_drawer)

	SignalBus.form_evolved.connect(_on_form_evolved)
	SignalBus.overflow_absorbed.connect(_on_overflow_absorbed)
	SignalBus.singularity_overload_triggered.connect(_on_singularity_overload_triggered)
	SignalBus.patch_acquired.connect(_on_patch_acquired)

	if GameState.current_form != null:
		apply_form(GameState.current_form, false)

	SignalBus.player_hp_changed.emit(hp, max_hp)
	SignalBus.player_shield_changed.emit(overload_shield, MAX_OVERLOAD_SHIELD, aegis_ready)
	SignalBus.detonate_cooldown_changed.emit(0.0, get_effective_detonate_cooldown())


func _exit_tree() -> void:
	if SignalBus.form_evolved.is_connected(_on_form_evolved):
		SignalBus.form_evolved.disconnect(_on_form_evolved)
	if SignalBus.overflow_absorbed.is_connected(_on_overflow_absorbed):
		SignalBus.overflow_absorbed.disconnect(_on_overflow_absorbed)
	if SignalBus.singularity_overload_triggered.is_connected(_on_singularity_overload_triggered):
		SignalBus.singularity_overload_triggered.disconnect(_on_singularity_overload_triggered)
	if SignalBus.patch_acquired.is_connected(_on_patch_acquired):
		SignalBus.patch_acquired.disconnect(_on_patch_acquired)


func get_effective_detonate_cooldown() -> float:
	return DETONATE_COOLDOWN * GameState.get_detonate_cooldown_mult()


func get_overflow_as_mult() -> float:
	var mult: float = 1.0
	if _blue_haste_buff_timer > 0.0:
		mult *= 1.15
	if _singularity_overclock_timer > 0.0:
		mult *= 1.15
	return mult


func get_total_damage_multiplier() -> float:
	return 1.2 if _singularity_overclock_timer > 0.0 else 1.0


func is_combat_active() -> bool:
	return not GameState.is_game_over and not GameState.is_intermission and not GameState.is_victory


func get_singularity_overclock_remaining() -> float:
	return _singularity_overclock_timer


func get_blue_haste_remaining() -> float:
	return _blue_haste_buff_timer


func flush_pending_intermission_fx() -> void:
	if _pending_intermission_evolve_fx and is_combat_active():
		_pending_intermission_evolve_fx = false
		_play_evolution_shockwave(_pending_evolve_fx_color)


func _refresh_move_speed() -> void:
	var form_mult: float = current_form.move_speed_multiplier if current_form != null else 1.0
	var blue_move_mult: float = 1.15 if _blue_haste_buff_timer > 0.0 else 1.0
	current_move_speed = BASE_MOVE_SPEED * form_mult * GameState.get_patch_move_speed_mult() * blue_move_mult


func _physics_process(delta: float) -> void:
	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		velocity = Vector2.ZERO
		return

	# 纯 2D 零惯性全向移动（响应 < 0.05s）
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input_vec * current_move_speed
	move_and_slide()

	if input_vec.length_squared() > 0.01:
		_facing_angle = input_vec.angle()
		if current_form != null and current_form.leaves_afterimage:
			_afterimage_timer -= delta
			if _afterimage_timer <= 0.0:
				_afterimage_timer = AFTERIMAGE_INTERVAL
				_spawn_afterimage()

	# 接触伤害检查（含极红贴身反伤）
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
	else:
		var overlapping: Array[Node2D] = hurtbox.get_overlapping_bodies()
		for body in overlapping:
			if is_instance_valid(body) and body.is_in_group(&"enemies") and body.has_method(&"get_contact_damage"):
				if bool(body.get("is_dead")):
					continue
				# 额外距离防线，彻底杜绝宽相首帧/原点残影误伤
				var e_rad: float = float(body.get("body_radius")) if body.get("body_radius") != null else 17.0
				if global_position.distance_to(body.global_position) > e_rad + 24.0:
					continue
				if current_form != null and current_form.has_thorns_and_aegis:
					var kb_dir: Vector2 = (body.global_position - global_position).normalized()
					if kb_dir.length_squared() < 0.001:
						kb_dir = Vector2.from_angle(randf() * TAU)
					if body.has_method(&"take_damage"):
						body.call(&"take_damage", THORNS_DAMAGE, kb_dir * 340.0, &"red_thorns")
				var dmg: float = float(body.call(&"get_contact_damage"))
				take_damage(dmg)
				break


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_material != null:
			_flash_material.set_shader_parameter(&"flash_amount", 0.0)

	if is_combat_active():
		if _blue_haste_buff_timer > 0.0:
			_blue_haste_buff_timer = maxf(_blue_haste_buff_timer - delta, 0.0)
			if _blue_haste_buff_timer <= 0.0:
				_refresh_move_speed()

		if _singularity_overclock_timer > 0.0:
			_singularity_overclock_timer = maxf(_singularity_overclock_timer - delta, 0.0)

		# 连续 4s 未获得新护盾时，临时过载护盾按每秒 2 点缓慢衰减
		if overload_shield > 0.0:
			_shield_no_gain_timer += delta
			if _shield_no_gain_timer >= SHIELD_DECAY_DELAY:
				var prev_s: float = overload_shield
				overload_shield = maxf(overload_shield - SHIELD_DECAY_RATE * delta, 0.0)
				if not is_equal_approx(prev_s, overload_shield):
					SignalBus.player_shield_changed.emit(overload_shield, MAX_OVERLOAD_SHIELD, false)

	# 视觉微动
	if current_form != null:
		match current_form.visual_style:
			&"red_saw", &"red_colossus":
				_ring_spin += delta * (2.6 if current_form.visual_style == &"red_colossus" else 2.1)
				outer_line.rotation = _ring_spin
				core_line.rotation = -_ring_spin * 0.45
				core_fill.rotation = core_line.rotation
			&"blue_jet", &"blue_phantom", &"blue_purple_prism":
				var target_rot: float = _facing_angle
				var active_weapon: Node = weapon_mount.get_child(0) if weapon_mount.get_child_count() > 0 else null
				if active_weapon != null and bool(active_weapon.get("has_target")):
					target_rot = float(active_weapon.get("aim_angle"))
				visual_root.rotation = lerp_angle(visual_root.rotation, target_rot, clampf(delta * 16.0, 0.0, 1.0))
				outer_line.rotation = 0.0
				core_line.rotation = 0.0
				core_fill.rotation = 0.0
			&"purple_nodes", &"purple_hive":
				_ring_spin += delta * 2.4
				outer_line.rotation = _ring_spin * 0.8
				core_line.rotation = -_ring_spin * 0.35
				core_fill.rotation = core_line.rotation
			&"red_blue_blade", &"red_purple_hammer":
				_ring_spin += delta * 3.0
				outer_line.rotation = _ring_spin
				core_line.rotation = 0.0
				core_fill.rotation = 0.0
			_:
				_ring_spin += delta * 0.65
				visual_root.rotation = sin(_ring_spin) * 0.06
				outer_line.rotation = 0.0
				core_line.rotation = 0.0
				core_fill.rotation = 0.0

	if _invuln_timer > 0.0:
		visual_root.modulate.a = 0.45 if sin(Time.get_ticks_msec() * 0.04) < 0.0 else 1.0
	else:
		visual_root.modulate.a = 1.0

	if GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		_update_chain_preview(delta, false)
		queue_redraw()
		return

	if _detonate_input_lock_timer > 0.0:
		_detonate_input_lock_timer = maxf(_detonate_input_lock_timer - delta, 0.0)

	# 冷却计时
	var eff_cd: float = get_effective_detonate_cooldown()
	if _detonate_cd_timer > 0.0:
		_detonate_cd_timer = maxf(_detonate_cd_timer - delta, 0.0)
		SignalBus.detonate_cooldown_changed.emit(_detonate_cd_timer, eff_cd)

	# 高亮最近可引爆碎片（320px 内）并刷新只读第一层连爆预览
	var target_changed: bool = _update_targeted_fragment()
	_update_chain_preview(delta, target_changed)

	# 右键 / 空格连锁引爆（防整备确认键穿透）
	if _detonate_input_lock_timer <= 0.0 and Input.is_action_just_pressed("detonate"):
		try_detonate()

	queue_redraw()


func _spawn_afterimage() -> void:
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container == null or current_form == null:
		return
	var ghost: Line2D = Line2D.new()
	ghost.z_index = 5
	ghost.closed = true
	ghost.width = 2.4
	ghost.points = current_form.core_polygon
	ghost.global_position = global_position
	ghost.global_rotation = visual_root.global_rotation
	ghost.default_color = Color(current_form.core_color.r * 1.4, current_form.core_color.g * 1.4, current_form.core_color.b * 1.4, 0.55)
	vfx_container.add_child(ghost)
	var tw: Tween = ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tw.tween_callback(ghost.queue_free)


func lock_detonate_input(duration: float = 0.2) -> void:
	_detonate_input_lock_timer = maxf(_detonate_input_lock_timer, duration)


func get_chain_preview_targets() -> Array[Node2D]:
	var alive: Array[Node2D] = []
	for n in _preview_neighbors:
		if is_instance_valid(n) and n.has_method(&"can_be_detonated") and bool(n.call(&"can_be_detonated")):
			alive.append(n)
	return alive


func _update_chain_preview(delta: float, force: bool = false) -> void:
	if _chain_preview_drawer == null or not is_instance_valid(_chain_preview_drawer):
		return
	if not GameState.chain_preview_enabled or not is_combat_active() or _detonate_cd_timer > 0.0:
		if not _preview_neighbors.is_empty():
			_preview_neighbors.clear()
		_chain_preview_drawer.queue_redraw()
		return
	if _targeted_fragment == null or not is_instance_valid(_targeted_fragment) or not bool(_targeted_fragment.call(&"can_be_detonated")):
		if not _preview_neighbors.is_empty():
			_preview_neighbors.clear()
		_chain_preview_drawer.queue_redraw()
		return

	_preview_refresh_timer -= delta
	if force or _preview_refresh_timer <= 0.0:
		_preview_refresh_timer = 0.08
		var all_frags: Array[Node] = get_tree().get_nodes_in_group(&"fragments")
		var eff_r: float = GameState.get_effective_chain_radius()
		_preview_neighbors = DATA_FRAGMENT_SCRIPT.find_chain_neighbors(_targeted_fragment, all_frags, eff_r)
	else:
		# 实时剔除已失效/吸收中/预点燃节点
		var valid: Array[Node2D] = []
		for n in _preview_neighbors:
			if is_instance_valid(n) and n.has_method(&"can_be_detonated") and bool(n.call(&"can_be_detonated")):
				valid.append(n)
		_preview_neighbors = valid
	_chain_preview_drawer.queue_redraw()


func _on_draw_chain_preview() -> void:
	if not GameState.chain_preview_enabled or not is_combat_active() or _detonate_cd_timer > 0.0:
		return
	if _targeted_fragment == null or not is_instance_valid(_targeted_fragment) or not bool(_targeted_fragment.call(&"can_be_detonated")):
		return
	if _preview_neighbors.is_empty():
		return

	var orig_pos: Vector2 = _targeted_fragment.global_position
	var c_type: int = int(_targeted_fragment.get("color_type"))
	var base_col: Color = GameState.get_color(c_type)
	var line_col: Color = Color(base_col.r, base_col.g, base_col.b, 0.36)
	var mark_col: Color = Color(base_col.r * 1.15, base_col.g * 1.15, base_col.b * 1.15, 0.5)

	var max_lines: int = mini(_preview_neighbors.size(), 6)
	for i in range(_preview_neighbors.size()):
		var nb: Node2D = _preview_neighbors[i]
		if not is_instance_valid(nb):
			continue
		var target_pos: Vector2 = nb.global_position
		if i < max_lines:
			_draw_preview_dashed_line(orig_pos, target_pos, line_col, 1.8)
		_draw_preview_shape_marker(target_pos, c_type, mark_col, 11.0 if i < max_lines else 6.5)


func _draw_preview_dashed_line(a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var diff: Vector2 = b - a
	var dist: float = diff.length()
	if dist < 8.0:
		return
	var dir: Vector2 = diff / dist
	var cursor: float = 12.0
	var dash: float = 9.0
	var gap: float = 7.0
	while cursor < dist - 10.0:
		var seg_end: float = minf(cursor + dash, dist - 10.0)
		_chain_preview_drawer.draw_line(a + dir * cursor, a + dir * seg_end, col, width, true)
		cursor += dash + gap


func _draw_preview_shape_marker(pos: Vector2, c_type: int, col: Color, r: float) -> void:
	match c_type:
		GameState.CodeColor.RED:
			_chain_preview_drawer.draw_rect(Rect2(pos - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), col, false, 1.5)
		GameState.CodeColor.BLUE:
			var d_pts: PackedVector2Array = PackedVector2Array([
				pos + Vector2(0.0, -r),
				pos + Vector2(r, 0.0),
				pos + Vector2(0.0, r),
				pos + Vector2(-r, 0.0),
				pos + Vector2(0.0, -r),
			])
			_chain_preview_drawer.draw_polyline(d_pts, col, 1.5, true)
		_:
			var h_pts: PackedVector2Array = PackedVector2Array()
			for k in range(6):
				h_pts.append(pos + Vector2.from_angle(TAU * float(k) / 6.0) * r)
			h_pts.append(h_pts[0])
			_chain_preview_drawer.draw_polyline(h_pts, col, 1.5, true)


func _update_targeted_fragment() -> bool:
	var best: Node2D = _find_nearest_fragment(DETONATE_SEARCH_RADIUS)
	if best == _targeted_fragment:
		return false
	if _targeted_fragment != null and is_instance_valid(_targeted_fragment) and _targeted_fragment.has_method(&"set_targeted"):
		_targeted_fragment.call(&"set_targeted", false)
	_targeted_fragment = best
	if _targeted_fragment != null and is_instance_valid(_targeted_fragment) and _targeted_fragment.has_method(&"set_targeted"):
		_targeted_fragment.call(&"set_targeted", true)
	return true


func _find_nearest_fragment(max_radius: float) -> Node2D:
	var fragments: Array[Node] = get_tree().get_nodes_in_group(&"fragments")
	var best: Node2D = null
	var best_dist_sq: float = max_radius * max_radius
	for node in fragments:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var frag: Node2D = node as Node2D
		if frag.has_method(&"can_be_detonated") and not bool(frag.call(&"can_be_detonated")):
			continue
		var d_sq: float = global_position.distance_squared_to(frag.global_position)
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best = frag
	return best


func try_detonate() -> bool:
	if _detonate_cd_timer > 0.0:
		return false

	var target: Node2D = _find_nearest_fragment(DETONATE_SEARCH_RADIUS)
	if target == null or not is_instance_valid(target):
		AudioManager.play_sfx(&"detonate_empty", 1.0, -7.0)
		SignalBus.detonate_failed_no_target.emit()
		return false

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var pulse_line: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			pulse_line.position = (vfx_container as Node2D).to_local(global_position)
		else:
			pulse_line.position = global_position
		vfx_container.add_child(pulse_line)
		var f_col: Color = GameState.get_color(int(target.get("color_type")))
		pulse_line.call(&"setup_line_pulse", global_position, target.global_position, f_col, 0.16)

	var eff_cd: float = get_effective_detonate_cooldown()
	_detonate_cd_timer = eff_cd
	SignalBus.detonate_cooldown_changed.emit(_detonate_cd_timer, eff_cd)

	var chain_id: int = GameState.allocate_detonation_chain_id()
	var chain_state: Dictionary = {"count": 0, "chain_id": chain_id}
	target.call(&"trigger_detonation", chain_state)
	return true


func apply_form(form: EvolutionFormData, with_evolution_fx: bool) -> void:
	if form == null:
		return
	current_form = form

	# 1. 武器解耦替换（立即停用旧武器逻辑，防止销毁当帧残留开火）
	for child in weapon_mount.get_children():
		child.set_process(false)
		child.set_physics_process(false)
		child.queue_free()
	if form.weapon_scene != null:
		var weapon_node: Node = form.weapon_scene.instantiate()
		weapon_mount.add_child(weapon_node)
		if weapon_node.has_method(&"setup"):
			weapon_node.call(&"setup", self, form)

	# 2. 更新移速、血量上限（按基础值 + 当前形态 + P06 重算，消除先红顺序优势）
	_refresh_move_speed()
	_recalculate_max_hp()

	# 极红移除每 6s 自动刷新霸体护盾（仅保留贴身反伤）
	aegis_ready = false
	SignalBus.player_shield_changed.emit(overload_shield, MAX_OVERLOAD_SHIELD, false)

	# 3. 更新几何外观与 HDR 配色
	var hdr_main: Color = Color(form.core_color.r * 1.85, form.core_color.g * 1.85, form.core_color.b * 1.85, 1.0)
	var hdr_accent: Color = Color(form.accent_color.r * 1.65, form.accent_color.g * 1.65, form.accent_color.b * 1.65, 1.0)

	core_line.points = form.core_polygon
	core_line.closed = true
	core_line.default_color = hdr_main
	core_line.width = 3.2

	outer_line.points = form.outer_polygon
	outer_line.closed = true
	outer_line.default_color = hdr_accent
	outer_line.width = 2.6 if form.tier >= 1 else 1.8

	core_fill.polygon = form.core_polygon
	if form.visual_style == &"blank":
		core_fill.color = Color(0.06, 0.09, 0.16, 0.55)
		visual_root.rotation = 0.0
	else:
		core_fill.color = Color(form.core_color.r, form.core_color.g, form.core_color.b, 0.34)
		if form.visual_style != &"blue_jet" and form.visual_style != &"blue_phantom" and form.visual_style != &"blue_purple_prism":
			visual_root.rotation = 0.0

	if with_evolution_fx:
		_play_evolution_shockwave(form.core_color)


func _play_evolution_shockwave(color: Color) -> void:
	AudioManager.play_sfx(&"evolve", 1.0, -2.0)
	SignalBus.camera_shake_requested.emit(10.0)
	SignalBus.hitstop_requested.emit(0.4, 0.25)

	var rad_sq: float = EVOLVE_KNOCKBACK_RADIUS * EVOLVE_KNOCKBACK_RADIUS
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		var diff: Vector2 = enemy.global_position - global_position
		if diff.length_squared() <= rad_sq:
			var dir: Vector2 = diff.normalized() if diff.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"apply_knockback"):
				enemy.call(&"apply_knockback", dir * EVOLVE_KNOCKBACK_FORCE)

	for bullet in get_tree().get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(bullet) or not (bullet is Node2D):
			continue
		if (bullet as Node2D).global_position.distance_squared_to(global_position) <= rad_sq:
			bullet.queue_free()

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var wave: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			wave.position = (vfx_container as Node2D).to_local(global_position)
		else:
			wave.position = global_position
		vfx_container.add_child(wave)
		wave.call(&"setup_shockwave", EVOLVE_KNOCKBACK_RADIUS, color)


func _recalculate_max_hp() -> void:
	var form_bonus: float = current_form.max_hp_bonus if current_form != null else 0.0
	var patch_bonus: float = float(GameState.get_patch_count(&"P06")) * 25.0
	var new_max_hp: float = BASE_MAX_HP + form_bonus + patch_bonus
	var delta_max: float = new_max_hp - max_hp
	max_hp = new_max_hp
	if delta_max > 0.0:
		hp = minf(hp + delta_max, max_hp)
	elif hp > max_hp:
		hp = max_hp
	SignalBus.player_hp_changed.emit(hp, max_hp)


func _on_form_evolved(new_form: Resource) -> void:
	var form_res: EvolutionFormData = new_form as EvolutionFormData
	if form_res == null:
		return
	if GameState.is_intermission:
		apply_form(form_res, false)
		_pending_intermission_evolve_fx = true
		_pending_evolve_fx_color = form_res.core_color
	else:
		apply_form(form_res, true)


func _on_overflow_absorbed(color_type: int, _value: int) -> void:
	match color_type:
		GameState.CodeColor.RED:
			# 吞噬红碎片：仅提供 +2 点临时过载护盾（上限 20），不直接回血
			overload_shield = minf(overload_shield + 2.0, MAX_OVERLOAD_SHIELD)
			_shield_no_gain_timer = 0.0
			SignalBus.player_shield_changed.emit(overload_shield, MAX_OVERLOAD_SHIELD, false)

		GameState.CodeColor.BLUE:
			# 吞噬蓝碎片：引爆 CD 立即 -0.25s + 3s 移速与攻速 +15%（不叠加只刷新）
			if _detonate_cd_timer > 0.0:
				_detonate_cd_timer = maxf(_detonate_cd_timer - 0.25, 0.0)
				SignalBus.detonate_cooldown_changed.emit(_detonate_cd_timer, get_effective_detonate_cooldown())
			_blue_haste_buff_timer = 3.0
			_refresh_move_speed()

		GameState.CodeColor.PURPLE:
			# 吞噬紫碎片：立即发射 1 枚自动追踪病毒飞弹（22 基础伤害）
			_fire_overload_missile()


func _fire_overload_missile() -> void:
	var proj_container: Node = get_tree().get_first_node_in_group(&"projectiles_container")
	if proj_container == null:
		proj_container = get_parent()
	if proj_container == null:
		return

	var best_enemy: Node2D = null
	var best_d_sq: float = 950.0 * 950.0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var d_sq: float = global_position.distance_squared_to(enemy.global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best_enemy = enemy

	var dmg: float = OVERLOAD_MISSILE_DAMAGE * get_total_damage_multiplier()
	var base_angle: float = (best_enemy.global_position - global_position).angle() if best_enemy != null else _facing_angle
	var dir: Vector2 = Vector2.from_angle(base_angle)
	var spawn_pos: Vector2 = global_position + dir * 20.0
	var missile: Node2D = OVERLOAD_MISSILE_SCENE.instantiate() as Node2D
	if proj_container is Node2D:
		missile.position = (proj_container as Node2D).to_local(spawn_pos)
	else:
		missile.position = spawn_pos
	proj_container.add_child(missile)
	missile.call(&"setup", dir, dmg, best_enemy)
	AudioManager.play_sfx(&"shoot_purple", randf_range(1.15, 1.35), -6.0)


func _on_singularity_overload_triggered(duration: float = SINGULARITY_OVERCLOCK_DURATION) -> void:
	# 奇点爆发：刷新 6s 奇点超频（全伤害 +20%、攻速 +15%，不叠加只刷新）
	_singularity_overclock_timer = maxf(duration, SINGULARITY_OVERCLOCK_DURATION)

	# 有限半径（280px）清除敌方普通弹幕与 AOE 伤害
	var rad_sq: float = SINGULARITY_BLAST_RADIUS * SINGULARITY_BLAST_RADIUS
	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	for bnode in get_tree().get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(bnode) or not (bnode is Node2D):
			continue
		var bullet: Node2D = bnode as Node2D
		if bullet.global_position.distance_squared_to(global_position) > rad_sq:
			continue
		if vfx_container != null:
			var sp: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
			if vfx_container is Node2D:
				sp.position = (vfx_container as Node2D).to_local(bullet.global_position)
			else:
				sp.position = bullet.global_position
			vfx_container.add_child(sp)
			sp.call(&"setup_death_burst", Color("#FFD166"), 16.0)
		bullet.queue_free()

	var blast_dmg: float = SINGULARITY_BLAST_DAMAGE * get_total_damage_multiplier()
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		if bool(enemy.get("is_dead")):
			continue
		var diff: Vector2 = enemy.global_position - global_position
		if diff.length_squared() <= rad_sq:
			var kb_dir: Vector2 = diff.normalized() if diff.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"take_damage"):
				enemy.call(&"take_damage", blast_dmg, kb_dir * 420.0, &"singularity_overload")

	if vfx_container != null:
		var gold_wave: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			gold_wave.position = (vfx_container as Node2D).to_local(global_position)
		else:
			gold_wave.position = global_position
		vfx_container.add_child(gold_wave)
		gold_wave.call(&"setup_shockwave", SINGULARITY_BLAST_RADIUS, Color("#FFD166"))
		var white_wave: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			white_wave.position = (vfx_container as Node2D).to_local(global_position)
		else:
			white_wave.position = global_position
		vfx_container.add_child(white_wave)
		white_wave.call(&"setup_shockwave", SINGULARITY_BLAST_RADIUS * 0.72, GameState.COLOR_WHITE)

	AudioManager.play_sfx(&"singularity", 1.0, -2.5)
	SignalBus.camera_shake_requested.emit(10.0)
	SignalBus.hitstop_requested.emit(0.05, 0.12)


func _on_patch_acquired(patch: Resource) -> void:
	var p: PatchData = patch as PatchData
	if p == null:
		return
	match p.patch_id:
		&"P05":
			_refresh_move_speed()
		&"P06":
			_recalculate_max_hp()
		&"P10":
			var eff_cd: float = get_effective_detonate_cooldown()
			_detonate_cd_timer = minf(_detonate_cd_timer, eff_cd)
			SignalBus.detonate_cooldown_changed.emit(_detonate_cd_timer, eff_cd)


func heal(amount: float) -> void:
	if GameState.is_game_over:
		return
	var new_hp: float = minf(hp + amount, max_hp)
	if not is_equal_approx(new_hp, hp):
		hp = new_hp
		SignalBus.player_hp_changed.emit(hp, max_hp)


func take_damage(amount: float) -> void:
	if _invuln_timer > 0.0 or GameState.is_game_over or GameState.is_intermission or GameState.is_victory:
		return

	# 满阶临时过载护盾吸收伤害（已移除极红 6s 霸体护盾）
	var remaining: float = amount
	if overload_shield > 0.0:
		var absorbed: float = minf(overload_shield, remaining)
		overload_shield -= absorbed
		remaining -= absorbed
		SignalBus.player_shield_changed.emit(overload_shield, MAX_OVERLOAD_SHIELD, false)
		if remaining <= 0.0:
			_invuln_timer = INVULN_DURATION
			AudioManager.play_sfx(&"shield_block", 1.18, -4.0)
			_apply_hurt_knockback(GameState.COLOR_BLUE, HURT_KNOCKBACK_RADIUS)
			return

	hp = maxf(hp - remaining, 0.0)
	_invuln_timer = INVULN_DURATION
	_flash_timer = 0.09
	if _flash_material != null:
		_flash_material.set_shader_parameter(&"flash_amount", 1.0)
	AudioManager.play_sfx(&"player_hit", randf_range(0.92, 1.08), -3.5)
	SignalBus.camera_shake_requested.emit(7.5)
	SignalBus.player_hp_changed.emit(hp, max_hp)
	_apply_hurt_knockback(GameState.COLOR_WHITE, HURT_KNOCKBACK_RADIUS)

	if hp <= 0.0:
		AudioManager.play_sfx(&"defeat", 1.0, -3.0)
		SignalBus.player_died.emit()


func _apply_hurt_knockback(wave_color: Color, radius: float) -> void:
	var hurt_rad_sq: float = radius * radius
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var enemy: Node2D = node as Node2D
		var diff: Vector2 = enemy.global_position - global_position
		if diff.length_squared() <= hurt_rad_sq:
			var dir: Vector2 = diff.normalized() if diff.length_squared() > 0.001 else Vector2.from_angle(randf() * TAU)
			if enemy.has_method(&"apply_knockback"):
				enemy.call(&"apply_knockback", dir * HURT_KNOCKBACK_FORCE)

	var vfx_container: Node = get_tree().get_first_node_in_group(&"vfx_container")
	if vfx_container != null:
		var hurt_wave: Node2D = EXPLOSION_VFX_SCENE.instantiate() as Node2D
		if vfx_container is Node2D:
			hurt_wave.position = (vfx_container as Node2D).to_local(global_position)
		else:
			hurt_wave.position = global_position
		vfx_container.add_child(hurt_wave)
		hurt_wave.call(&"setup_shockwave", radius, wave_color)


func _draw() -> void:
	# 极淡的 75px 精准拾取半径提示圈（P08 时高亮提示）
	var ring_col: Color = Color(0.94, 0.96, 1.0, 0.14)
	if current_form != null and current_form.tier >= 1:
		var fc: Color = current_form.core_color
		ring_col = Color(fc.r, fc.g, fc.b, 0.22)
	draw_arc(Vector2.ZERO, PICKUP_RADIUS, 0.0, TAU, 36, ring_col, 1.2, true)

	# 1/2 阶紫色形态：环绕 3 颗旋转紫节点
	if current_form != null and (current_form.visual_style == &"purple_nodes" or current_form.visual_style == &"purple_hive"):
		var orbit_r: float = 34.0 if current_form.visual_style == &"purple_nodes" else 40.0
		var node_count: int = 3
		for i in range(node_count):
			var ang: float = _ring_spin + TAU * float(i) / float(node_count)
			var pos: Vector2 = Vector2.from_angle(ang) * orbit_r
			draw_circle(pos, 5.2, Color(1.85, 0.45, 2.35, 0.95))
			draw_circle(pos, 2.4, Color(2.3, 2.1, 2.5, 1.0))

	# 过载护盾环
	if overload_shield > 0.0:
		var ratio: float = clampf(overload_shield / MAX_OVERLOAD_SHIELD, 0.0, 1.0)
		draw_arc(Vector2.ZERO, 33.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 28, Color(0.2, 2.0, 2.4, 0.78), 2.4, true)

	# 奇点超频光环（6s 临时全伤害+20% / 攻速+15%）
	if _singularity_overclock_timer > 0.0:
		draw_arc(Vector2.ZERO, 40.0, 0.0, TAU, 36, Color(2.1, 1.7, 0.55, 0.7), 2.2, true)
