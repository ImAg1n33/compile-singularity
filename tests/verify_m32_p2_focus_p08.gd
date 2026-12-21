extends SceneTree

# M3.2 P2-04 (Same-frame F1 Focus Safety), P2-05 (P08 Copy & Pickup Boundaries),
# and P2-06 (10-round Restart Object/Node Growth Check).

var _failures: Array[String] = []
var _checks: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _key(k: int) -> void:
	for pr in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pr
		root.push_input(ev)
		await process_frame


func _key_down_same_frame(k: int) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = true
	root.push_input(ev)


func _key_up(k: int) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = false
	root.push_input(ev)


func _clear_arena(m: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in m.get_node("ProjectilesContainer").get_children(): c.free()
	for c in m.get_node("VFXContainer").get_children(): c.free()


func _find_patch(gs: Node, pid: StringName) -> Resource:
	for p in gs.get("_patch_catalog"):
		if p.patch_id == pid:
			return p
	return null


func _test_pickup_boundary(m: Node2D, p: Node2D, color_type: int, dist: float, expect_absorbed: bool, label: String) -> void:
	var fc: Node = m.get_node("FragmentsContainer")
	for c in fc.get_children():
		c.free()
	var fpack: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var f: Node2D = fpack.instantiate() as Node2D
	f.position = p.global_position + Vector2(dist, 0.0)
	fc.add_child(f)
	f.call(&"setup", color_type, 1, Vector2.ZERO, false)
	if f.get("_active_tween") != null:
		(f.get("_active_tween") as Tween).kill()
	f.set("is_ejecting", false)
	f.set("is_pickup_locked", false)
	f.set("_guard_timer", 0.0)
	f.global_position = p.global_position + Vector2(dist, 0.0)
	await _wait_frames(3)
	var absorbed: bool = bool(f.get("is_being_absorbed"))
	_assert(absorbed == expect_absorbed, "05: %s dist=%.0f color=%d absorbed=%s expect=%s" % [label, dist, color_type, str(absorbed), str(expect_absorbed)])
	f.free()


func _run() -> void:
	print("=== M3.2 P2-04 FOCUS + P2-05 P08 + RESTART GROWTH START ===")
	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")

	# ---------------------------------------------------------
	# 04: Same-frame / +1 / +6 frame F1 restart matrix x 3 reps
	# ---------------------------------------------------------
	print("--- [04] F1 Restart Focus Matrix ---")
	change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait_frames(5)

	var screens: Array[String] = ["patch", "port", "boss_confirm", "gameover", "victory", "pause"]
	var delays: Array[int] = [0, 1, 6]
	var f1_pass_count: int = 0
	var p06_res: Resource = _find_patch(gs, &"P06")
	for scr in screens:
		for dly in delays:
			for rep in range(3):
				var m: Node2D = current_scene as Node2D
				var old_main_id: int = m.get_instance_id()
				var old_epoch: int = int(gs.get("spawn_epoch"))
				var sp: Node2D = m.get_node("TestSpawner") as Node2D
				var p: Node2D = m.get_node("Player") as Node2D
				var iu: CanvasLayer = m.get_node("IntermissionUI") as CanvasLayer
				var pm: CanvasLayer = m.get_node("PauseMenu") as CanvasLayer
				sp.call(&"stop_wave")
				# Dirty state BEFORE F1 so reset assertions are genuinely non-trivial
				gs.call(&"install_patch", p06_res)
				p.set("hp", 42.0)
				match scr:
					"patch":
						bus.wave_cleared.emit(1)
					"port":
						bus.wave_cleared.emit(1)
						iu.call(&"_show_port_step")
					"boss_confirm":
						bus.wave_cleared.emit(5)
						iu.call(&"_show_port_step")
					"gameover":
						p.set("_invuln_timer", 0.0)
						p.call(&"take_damage", 999.0)
					"victory":
						bus.game_victory.emit()
					"pause":
						pm.call(&"open_pause")
				if dly > 0:
					await _wait_frames(dly)
				_key_down_same_frame(KEY_F1)
				await process_frame
				_key_up(KEY_F1)
				await _wait_frames(6)
				var new_m: Node2D = current_scene as Node2D
				var new_p: Node2D = new_m.get_node("Player") as Node2D if (new_m != null and new_m.has_node("Player")) else null
				var focus_after: Control = root.gui_get_focus_owner()
				var ok: bool = (
					new_m != null and new_m.name == "Main" and new_m.get_instance_id() != old_main_id
					and int(gs.get("spawn_epoch")) > old_epoch
					and int(gs.get("current_wave")) == 1
					and new_p != null and is_equal_approx(float(new_p.get("hp")), 100.0) and is_equal_approx(float(new_p.get("max_hp")), 100.0)
					and gs.get("current_form") != null and StringName(gs.get("current_form").form_id) == &"blank"
					and (gs.get("installed_patches") as Array).is_empty()
					and focus_after == null
					and not bool(gs.get("is_intermission")) and not bool(gs.get("is_game_over")) and not bool(gs.get("is_victory"))
					and not paused and is_equal_approx(Engine.time_scale, 1.0)
				)
				if ok:
					f1_pass_count += 1
				else:
					_assert(false, "04.1: %s delay=%d rep=%d clean reset failed (new_id_diff=%s epoch=%d>%d w=%d hp=%.1f/%.1f form=%s patches=%d focus=%s)" % [
						scr, dly, rep, str(new_m != null and new_m.get_instance_id() != old_main_id),
						int(gs.get("spawn_epoch")), old_epoch, int(gs.get("current_wave")),
						float(new_p.get("hp")) if new_p != null else -1.0, float(new_p.get("max_hp")) if new_p != null else -1.0,
						String(gs.get("current_form").form_id) if gs.get("current_form") != null else "null",
						(gs.get("installed_patches") as Array).size(), str(focus_after)
					])
	_assert(f1_pass_count == 54, "04.1: All 54/54 F1 restarts verified unique run, W1, 100/100, blank, empty patches, null focus, ts=1.0 (passed=%d/54)" % f1_pass_count)

	# Rapid-click / double-install / page-skip / accidental-detonate guard check
	var mr: Node2D = current_scene as Node2D
	var pr: Node2D = mr.get_node("Player") as Node2D
	var iu_r: CanvasLayer = mr.get_node("IntermissionUI") as CanvasLayer
	mr.get_node("TestSpawner").call(&"stop_wave")
	bus.wave_cleared.emit(1)
	await _wait_frames(3)
	var cr_r: HBoxContainer = iu_r.get("cards_row") as HBoxContainer
	var first_patch_btn: Button = cr_r.get_child(0).get_child(0).get_child(-1) as Button
	# 1) Click during input lock guard -> ignored
	first_patch_btn.pressed.emit()
	_assert((gs.get("installed_patches") as Array).size() == 0, "04.3: Rapid click inside input lock window is ignored")
	# 2) Wait until unlocked, emit double press in SAME frame -> only 1 patch installed, stays on port step
	while bool(iu_r.call(&"_is_input_locked")):
		await process_frame
	first_patch_btn.pressed.emit()
	first_patch_btn.pressed.emit()
	await _wait_frames(4)
	_assert((gs.get("installed_patches") as Array).size() == 1 and bool(gs.get("is_intermission")) and String(iu_r.get("title_label").text).contains("WAVE 2"), "04.3: Double click on patch card installs exactly 1 patch and stays on port step")
	# 3) Wait until unlocked, emit double press on port card -> enters Wave 2 once with detonate input lock active
	while bool(iu_r.call(&"_is_input_locked")):
		await process_frame
	var first_port_btn: Button = cr_r.get_child(0).get_child(0).get_child(-1) as Button
	first_port_btn.pressed.emit()
	first_port_btn.pressed.emit()
	await _wait_frames(2)
	_assert(int(gs.get("current_wave")) == 2 and not bool(gs.get("is_intermission")) and float(pr.get("_detonate_input_lock_timer")) > 0.05, "04.3: Double click on port card enters Wave 2 once with detonate input lock")
	# Restart cleanly before keyboard flow check
	await _key(KEY_F1)
	await _wait_frames(6)

	# Keyboard & mouse focus usability check
	var mk: Node2D = current_scene as Node2D
	mk.get_node("TestSpawner").call(&"stop_wave")
	bus.wave_cleared.emit(1)
	await _wait_frames(5)
	var f0: Control = root.gui_get_focus_owner()
	_assert(f0 != null and f0 is Button, "04: Patch page sets valid initial button focus")
	await _key(KEY_RIGHT)
	var f1: Control = root.gui_get_focus_owner()
	_assert(f1 != null and f1 != f0, "04: Right arrow moves focus to next patch button")
	var iu_k: CanvasLayer = mk.get_node("IntermissionUI") as CanvasLayer
	while bool(iu_k.call(&"_is_input_locked")):
		await process_frame
	await _key(KEY_ENTER)
	await _wait_frames(5)
	_assert(String(iu_k.get("title_label").text).contains("WAVE 2"), "04: Enter advances from patch to port step")
	var fp: Control = root.gui_get_focus_owner()
	_assert(fp != null and fp is Button, "04: Port page sets valid initial button focus")
	while bool(iu_k.call(&"_is_input_locked")):
		await process_frame
	await _key(KEY_ENTER)
	await _wait_frames(4)
	_assert(int(gs.get("current_wave")) == 2 and not bool(gs.get("is_intermission")), "04: Pure keyboard enters Wave 2")

	# ---------------------------------------------------------
	# 05: P08 dynamic copy & exact pickup boundaries
	# ---------------------------------------------------------
	print("--- [05] P08 Dynamic Copy & Pickup Boundaries ---")
	var m5: Node2D = current_scene as Node2D
	var iu5: CanvasLayer = m5.get_node("IntermissionUI") as CanvasLayer
	var p5: Node2D = m5.get_node("Player") as Node2D
	m5.get_node("TestSpawner").call(&"stop_wave")
	_clear_arena(m5)
	var p08: Resource = _find_patch(gs, &"P08")

	# Tier 0 copy (not owned)
	gs.call(&"reset_run")
	var d_t0: String = String(iu5.call(&"_build_patch_dynamic_desc", p08))
	_assert(d_t0.contains("75") and d_t0.contains("空白") and d_t0.contains("150") and d_t0.contains("105") and not d_t0.contains("当前形态同色碎片拾取半径翻倍（75 → 150 px）"), "05: Tier 0 P08 copy clarifies Blank stays 75px (%s)" % d_t0)

	# Tier 1 copy per color
	var color_names: Dictionary = {1: "红", 2: "蓝", 3: "紫"}
	for c in [1, 2, 3]:
		gs.call(&"reset_run")
		bus.fragment_absorbed.emit(c, 15)
		await _wait_frames(2)
		Engine.time_scale = 1.0
		var d_t1: String = String(iu5.call(&"_build_patch_dynamic_desc", p08))
		_assert(d_t1.contains(String(color_names[c]) + "色") and d_t1.contains("75 → 150") and d_t1.contains("75 px"), "05: Tier 1 (%s) P08 copy names exact active/inactive colors (%s)" % [String(color_names[c]), d_t1])

	# Tier 2 copy (not owned & owned)
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(2, 15)
	bus.fragment_absorbed.emit(2, 30)
	await _wait_frames(2)
	Engine.time_scale = 1.0
	var d_t2: String = String(iu5.call(&"_build_patch_dynamic_desc", p08))
	_assert(d_t2.contains("+40%") and d_t2.contains("105"), "05: Tier 2 P08 copy states +40%% 75->105 (%s)" % d_t2)
	gs.call(&"install_patch", p08)
	var d_t2_owned: String = String(iu5.call(&"_build_patch_dynamic_desc", p08))
	_assert(d_t2_owned.contains("已生效") or d_t2_owned.contains("不叠加"), "05: Owned P08 copy states already active/non-stacking (%s)" % d_t2_owned)

	# Exact pickup boundaries with P08 installed
	# 1) Blank core: all colors 74 yes / 76 no
	gs.call(&"reset_run")
	p5.global_position = Vector2.ZERO
	gs.call(&"install_patch", p08)
	for c in [1, 2, 3]:
		await _test_pickup_boundary(m5, p5, c, 74.0, true, "Blank+P08")
		await _test_pickup_boundary(m5, p5, c, 76.0, false, "Blank+P08")

	# 2) All 3 Tier-1 forms: active color 149 yes / 151 no; inactive colors 74 yes / 76 no
	var t1_forms: Array[Dictionary] = [
		{"c": 1, "id": "red_t1"},
		{"c": 2, "id": "blue_t1"},
		{"c": 3, "id": "purple_t1"},
	]
	for tf in t1_forms:
		gs.call(&"reset_run")
		p5.global_position = Vector2.ZERO
		gs.call(&"install_patch", p08)
		bus.fragment_absorbed.emit(int(tf["c"]), 15)
		await _wait_frames(2)
		Engine.time_scale = 1.0
		for c in [1, 2, 3]:
			if c == int(tf["c"]):
				await _test_pickup_boundary(m5, p5, c, 149.0, true, String(tf["id"]) + "+P08_active")
				await _test_pickup_boundary(m5, p5, c, 151.0, false, String(tf["id"]) + "+P08_active")
			else:
				await _test_pickup_boundary(m5, p5, c, 74.0, true, String(tf["id"]) + "+P08_other")
				await _test_pickup_boundary(m5, p5, c, 76.0, false, String(tf["id"]) + "+P08_other")

	# 3) All 6 Tier-2 forms: all colors 104 yes / 106 no
	var t2_pairs: Array[Array] = [
		[1, 1, "red_t2"], [2, 2, "blue_t2"], [3, 3, "purple_t2"],
		[1, 2, "red_blue_t2"], [1, 3, "red_purple_t2"], [2, 3, "blue_purple_t2"],
	]
	for tp in t2_pairs:
		gs.call(&"reset_run")
		p5.global_position = Vector2.ZERO
		gs.call(&"install_patch", p08)
		bus.fragment_absorbed.emit(int(tp[0]), 15)
		await _wait_frames(2)
		bus.fragment_absorbed.emit(int(tp[1]), 30)
		await _wait_frames(2)
		Engine.time_scale = 1.0
		for c in [1, 2, 3]:
			await _test_pickup_boundary(m5, p5, c, 104.0, true, String(tp[2]) + "+P08")
			await _test_pickup_boundary(m5, p5, c, 106.0, false, String(tp[2]) + "+P08")

	# 05.2 Joint regression of key patches (P01, P02, P04, P06, P10)
	gs.call(&"reset_run")
	var p01: Resource = _find_patch(gs, &"P01")
	var p02: Resource = _find_patch(gs, &"P02")
	var p04: Resource = _find_patch(gs, &"P04")
	var p06: Resource = _find_patch(gs, &"P06")
	var p10: Resource = _find_patch(gs, &"P10")
	gs.call(&"install_patch", p01)
	_assert(is_equal_approx(float(gs.call(&"get_explosion_damage_mult")), 1.4) and is_equal_approx(float(gs.call(&"get_explosion_radius_mult")), 1.2), "05.2: P01 damage=+40%% radius=+20%%")
	gs.call(&"install_patch", p02)
	_assert(is_equal_approx(float(gs.call(&"get_effective_chain_radius")), 160.0 * 1.35) and is_equal_approx(float(gs.call(&"get_chain_damage_step")), 0.08), "05.2: P02 chain radius=+35%% step=+8%%")
	gs.call(&"install_patch", p04)
	_assert(int(gs.call(&"get_current_threshold")) == 12, "05.2: P04 reduces T1 threshold 15->12")
	gs.call(&"install_patch", p06)
	_assert(is_equal_approx(float(p5.get("max_hp")), 125.0), "05.2: P06 increases max_hp 100->125")
	gs.call(&"install_patch", p10)
	var p10_desc: String = String(iu5.call(&"_build_patch_dynamic_desc", p10))
	_assert(is_equal_approx(float(p5.call(&"get_effective_detonate_cooldown")), 0.8 * 0.65) and p10_desc.contains("0.52s"), "05.2: P10 cooldown=0.52s matches dynamic copy (%s)" % p10_desc)

	# ---------------------------------------------------------
	# 06: 10-round restart object / node / orphan growth check
	# ---------------------------------------------------------
	print("--- [06] 10-Round Restart Object/Node Growth ---")
	var obj_counts: Array[int] = []
	var node_counts: Array[int] = []
	var orphan_counts: Array[int] = []
	for r in range(10):
		await _key(KEY_F1)
		await _wait_frames(20) # let wave 1 run briefly
		var oc: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var nc: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var orc: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		obj_counts.append(oc)
		node_counts.append(nc)
		orphan_counts.append(orc)
		print("RESTART_MEM round=%d objects=%d nodes=%d orphans=%d" % [r + 1, oc, nc, orc])
	var obj_growth: int = obj_counts[9] - obj_counts[2]
	var node_growth: int = node_counts[9] - node_counts[2]
	_assert(node_growth <= 40, "06: Node count stable across 10 restarts (r3=%d -> r10=%d, delta=%d)" % [node_counts[2], node_counts[9], node_growth])
	_assert(obj_growth <= 120, "06: Object count stable across 10 restarts (r3=%d -> r10=%d, delta=%d)" % [obj_counts[2], obj_counts[9], obj_growth])
	print("RESTART_MEM_SUMMARY obj_delta_r3_r10=%d node_delta_r3_r10=%d orphan_r10=%d" % [obj_growth, node_growth, orphan_counts[9]])

	print("=== M3.2 P2-04/05/MEM SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _failures.is_empty() else 1)
