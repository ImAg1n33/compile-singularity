extends SceneTree

var _failures: Array[String] = []
var _checks: int = 0
var _damage_log: Array[Dictionary] = []
var _kills: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run_all_tests")


func _clear_arena(main_node: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in main_node.get_node("ProjectilesContainer").get_children():
		c.free()
	for c in main_node.get_node("VFXContainer").get_children():
		c.free()


func _find_patch(gs: Node, pid: StringName) -> Resource:
	for p in gs.call(&"roll_patch_choices", 20):
		if p.patch_id == pid:
			return p
	return null


func _run_all_tests() -> void:
	print("=== P2 FEATURES VERIFICATION START (08 / 09 / 10 / 11) ===")

	var gs: Node = root.get_node("GameState")
	var bus: Node = root.get_node("SignalBus")
	bus.damage_dealt.connect(func(t: Node2D, amt: float, src: StringName) -> void:
		_damage_log.append({"target_id": t.get_instance_id() if is_instance_valid(t) else 0, "amount": amt, "source": src})
	)
	bus.enemy_killed.connect(func(_e: Node2D, _c: int, _s: StringName) -> void: _kills += 1)

	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var player: Node2D = main_node.get_node("Player") as Node2D
	var weapon_mount: Node2D = player.get_node("WeaponMount") as Node2D
	var hud: CanvasLayer = main_node.get_node("BattleHUD") as CanvasLayer
	var intermission_ui: CanvasLayer = main_node.get_node("IntermissionUI") as CanvasLayer
	var frag_container: Node = main_node.get_node("FragmentsContainer")
	var enemy_container: Node = main_node.get_node("EnemiesContainer")
	var frag_packed: PackedScene = load("res://scenes/objects/DataFragment.tscn") as PackedScene
	var enemy_packed: PackedScene = load("res://scenes/enemies/BaseEnemy.tscn") as PackedScene
	var brute_data: Resource = load("res://resources/enemies/enemy_brute.tres")

	spawner.call(&"stop_wave")
	_clear_arena(main_node)

	# =========================================================
	# 08: Intermission summary, patch previews, HUD BossPanel
	# =========================================================
	print("--- [08] UI Clarity & Focus ---")
	gs.call(&"reset_run")
	bus.fragment_absorbed.emit(2, 13)
	player.set("hp", 42.0)
	gs.set("is_intermission", true)
	intermission_ui.call(&"open_intermission", 1)
	await process_frame
	var sum_text: String = String(intermission_ui.get_node("Overlay/Center/MainVBox/SummaryPanel/SummaryLabel").text)
	_assert(sum_text.contains("42/") and sum_text.contains("蓝 13/15"), "08: Summary shows injured HP and 13/15 blue (%s)" % sum_text.replace("\n", " | "))

	# Tier 1 next 3 evolution outcomes
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(2, 2) # evolves to blue_t1
	gs.set("is_intermission", true)
	intermission_ui.call(&"_refresh_summary")
	var sum_t1: String = String(intermission_ui.get_node("Overlay/Center/MainVBox/SummaryPanel/SummaryLabel").text)
	_assert(sum_t1.contains("回环锯波") and sum_t1.contains("相干射线") and sum_t1.contains("谐波分频"), "08: T1 summary shows 3 exact evolution outcomes")

	# Dynamic P08 & P04 max-tier descriptions
	var p08: Resource = _find_patch(gs, &"P08")
	var p04: Resource = _find_patch(gs, &"P04")
	var p10: Resource = _find_patch(gs, &"P10")
	var p06: Resource = _find_patch(gs, &"P06")
	gs.set("is_intermission", false)
	bus.fragment_absorbed.emit(2, 30) # blue_t2
	bus.fragment_absorbed.emit(1, 23) # 23/35
	gs.set("is_intermission", true)
	var d_p08: String = String(intermission_ui.call(&"_build_patch_dynamic_desc", p08))
	var d_p04: String = String(intermission_ui.call(&"_build_patch_dynamic_desc", p04))
	var d_p10: String = String(intermission_ui.call(&"_build_patch_dynamic_desc", p10))
	var d_p06: String = String(intermission_ui.call(&"_build_patch_dynamic_desc", p06))
	_assert(d_p08.contains("+40%") and d_p08.contains("105"), "08: Max-tier P08 clearly states all-color +40% (75->105px)")
	_assert(d_p04.contains("35") and d_p04.contains("28"), "08: Max-tier P04 shows 35->28")
	_assert(d_p10.contains("0.80s") and d_p10.contains("0.52s"), "08: P10 shows exact cooldown before/after")
	_assert(d_p06.contains("→"), "08: P06 shows max HP before/after")

	# First-time max-tier hint bar shown
	var tut_lbl: Label = hud.get_node("Root/TutorialPanel/TutorialLabel") as Label
	_assert(tut_lbl.text.contains("满阶过载") and hud.get_node("Root/TutorialPanel").visible, "08: First-time max-tier hint shown")

	# 4-card bounty width check fits 1280x720
	gs.set("next_patch_choice_count", 4)
	intermission_ui.call(&"open_intermission", 3)
	await process_frame
	await process_frame
	var cards_row: HBoxContainer = intermission_ui.get_node("Overlay/Center/MainVBox/CardsRow") as HBoxContainer
	_assert(cards_row.get_child_count() == 4 and cards_row.size.x <= 1220.0, "08: 4-card bounty row fits 1280px (width=%.1f)" % cards_row.size.x)
	intermission_ui.get_node("Overlay").visible = false
	Engine.time_scale = 1.0

	# Input lock prevents Space confirm from triggering immediate detonate
	intermission_ui.call(&"_finish_intermission", gs.call(&"make_balanced_port", "Test", "安全"))
	_assert(float(player.get("_detonate_input_lock_timer")) > 0.1, "08: Closing intermission sets detonate input lock")
	player.set("_detonate_input_lock_timer", 0.0)
	gs.set("is_intermission", false)

	# PauseMenu focus
	var pause_menu: CanvasLayer = main_node.get_node("PauseMenu") as CanvasLayer
	pause_menu.call(&"open_pause")
	await process_frame
	_assert(pause_menu.get_node("Overlay/Center/Panel/VBox/ButtonsRow/ResumeBtn").has_focus(), "08: PauseMenu ResumeBtn grabs focus")
	pause_menu.call(&"close_pause")

	# BossPanel compact height & no blocking CompileBanner on spawn/phase shift
	hud.get_node("Root/CompileBanner").visible = false
	hud.set("_banner_active", false)
	bus.boss_spawned.emit("核心杀毒网关", 2200.0)
	bus.boss_phase_changed.emit(2)
	bus.boss_phase_changed.emit(3)
	var boss_panel: Control = hud.get_node("Root/BossPanel") as Control
	_assert(boss_panel.size.y <= 52.0, "08: BossPanel is compact (height=%.1f)" % boss_panel.size.y)
	_assert(not hud.get_node("Root/CompileBanner").visible, "08: Boss spawn/phase shift does NOT show blocking CompileBanner")

	# Singularity banner only once
	hud.set("_singularity_banner_shown", false)
	hud.call(&"_on_singularity_overload_triggered", 6.0)
	var first_shown: bool = hud.get_node("Root/CompileBanner").visible
	hud.get_node("Root/CompileBanner").visible = false
	hud.set("_banner_active", false)
	hud.call(&"_on_singularity_overload_triggered", 6.0)
	var second_shown: bool = hud.get_node("Root/CompileBanner").visible
	_assert(first_shown and not second_shown, "08: Singularity full CompileBanner shown only first time")

	# =========================================================
	# 09: Read-only Chain Preview
	# =========================================================
	print("--- [09] Read-only Chain Preview ---")
	gs.call(&"reset_run")
	_clear_arena(main_node)
	player.global_position = Vector2.ZERO
	player.set("_detonate_cd_timer", 0.0)
	player.set("_targeted_fragment", null)
	gs.set("chain_preview_enabled", true)

	var make_frag := func(col: int, pos: Vector2) -> Node2D:
		var f: Node2D = frag_packed.instantiate() as Node2D
		f.position = pos
		frag_container.add_child(f)
		f.call(&"setup", col, 1, Vector2.ZERO, false)
		f.call(&"set_deferred", &"is_ejecting", false)
		f.set("is_ejecting", false)
		f.set("is_pickup_locked", false)
		if f.get("_active_tween") != null:
			(f.get("_active_tween") as Tween).kill()
		f.global_position = pos
		return f

	var b1: Node2D = make_frag.call(2, Vector2(100.0, 0.0))
	var r1: Node2D = make_frag.call(1, Vector2(130.0, 0.0))
	var b2: Node2D = make_frag.call(2, Vector2(250.0, 0.0))
	await process_frame

	player.call(&"_update_targeted_fragment")
	player.call(&"_update_chain_preview", 0.0, true)
	_assert(player.get("_targeted_fragment") == b1, "09: Nearest fragment b1 (100px) is targeted")
	var pv_list: Array = player.call(&"get_chain_preview_targets")
	_assert(pv_list.size() == 1 and pv_list[0] == b2, "09: Preview connects ONLY same-color b2 (ignores red r1)")

	# Real detonation pops b1 & b2, leaves r1 untouched
	player.call(&"try_detonate")
	var t_wait: SceneTreeTimer = create_timer(0.25)
	await t_wait.timeout
	await process_frame
	_assert(not is_instance_valid(b1) and not is_instance_valid(b2), "09: Real detonate pops both b1 and b2")
	_assert(is_instance_valid(r1), "09: Hetero red fragment r1 survives")

	# 300px disconnected -> P02 (216px chain radius) connects both preview and real!
	player.set("_detonate_cd_timer", 0.0)
	player.set("_targeted_fragment", null)
	r1.free()
	var nb1: Node2D = make_frag.call(2, Vector2(100.0, 0.0))
	var nb2: Node2D = make_frag.call(2, Vector2(300.0, 0.0)) # dist = 200px > 160px
	await process_frame
	player.call(&"_update_targeted_fragment")
	player.call(&"_update_chain_preview", 0.0, true)
	_assert((player.call(&"get_chain_preview_targets") as Array).is_empty(), "09: 200px gap disconnected without P02")
	var p02: Resource = _find_patch(gs, &"P02")
	gs.call(&"install_patch", p02) # chain radius = 160 * 1.35 = 216px
	player.call(&"_update_chain_preview", 0.0, true)
	var pv_p02: Array = player.call(&"get_chain_preview_targets")
	_assert(pv_p02.size() == 1 and pv_p02[0] == nb2, "09: P02 (216px) connects nb1 -> nb2 in preview")
	player.call(&"try_detonate")
	var t_wait2: SceneTreeTimer = create_timer(0.25)
	await t_wait2.timeout
	await process_frame
	_assert(not is_instance_valid(nb1) and not is_instance_valid(nb2), "09: P02 real detonation matches preview")

	# Red closer -> becomes targeted; empty -> no cooldown
	player.set("_detonate_cd_timer", 0.0)
	player.set("_targeted_fragment", null)
	var r_close: Node2D = make_frag.call(1, Vector2(50.0, 0.0))
	var b_far: Node2D = make_frag.call(2, Vector2(150.0, 0.0))
	player.call(&"_update_targeted_fragment")
	_assert(player.get("_targeted_fragment") == r_close, "09: Closer red fragment becomes targeted")
	r_close.free()
	b_far.free()
	_assert(not bool(player.call(&"try_detonate")) and is_equal_approx(float(player.get("_detonate_cd_timer")), 0.0), "09: Detonate with no target does NOT enter cooldown")

	# Preview clears on cooldown / intermission / death / toggle off
	var p_a: Node2D = make_frag.call(2, Vector2(90.0, 0.0))
	var p_b: Node2D = make_frag.call(2, Vector2(180.0, 0.0))
	player.call(&"_update_targeted_fragment")
	player.call(&"_update_chain_preview", 0.0, true)
	_assert((player.call(&"get_chain_preview_targets") as Array).size() == 1, "09: Preview active before state checks")
	player.set("_detonate_cd_timer", 0.5)
	player.call(&"_update_chain_preview", 0.0, true)
	_assert((player.call(&"get_chain_preview_targets") as Array).is_empty(), "09: Preview clears during cooldown")
	player.set("_detonate_cd_timer", 0.0)
	gs.set("is_intermission", true)
	player.call(&"_update_chain_preview", 0.0, true)
	_assert((player.call(&"get_chain_preview_targets") as Array).is_empty(), "09: Preview clears during intermission")
	gs.set("is_intermission", false)
	gs.set("chain_preview_enabled", false)
	player.call(&"_update_chain_preview", 0.0, true)
	_assert((player.call(&"get_chain_preview_targets") as Array).is_empty(), "09: Preview clears when chain_preview_enabled=false")
	gs.set("chain_preview_enabled", true)
	p_a.free()
	p_b.free()

	# =========================================================
	# 10: BlastHammer Debris for One-Shot Kills
	# =========================================================
	print("--- [10] Hammer Debris ---")
	gs.call(&"reset_run")
	_clear_arena(main_node)
	var rp_form: Resource = load("res://resources/forms/form_red_purple_t2.tres")
	var orig_crit: float = float(rp_form.get("crit_chance_bonus"))
	rp_form.set("crit_chance_bonus", 0.0)
	gs.set("hammer_debris_enabled", true)
	gs.set("current_tier", 2)
	gs.set("current_form", rp_form)
	player.call(&"apply_form", rp_form, false)
	var hammer: Node2D = weapon_mount.get_child(weapon_mount.get_child_count() - 1) as Node2D
	hammer.set_process(false)
	player.global_position = Vector2.ZERO

	var m1: Node2D = enemy_packed.instantiate() as Node2D
	m1.position = Vector2(120.0, 0.0)
	enemy_container.add_child(m1)
	m1.call(&"setup", brute_data, false)
	var m2: Node2D = enemy_packed.instantiate() as Node2D
	m2.position = Vector2(260.0, 0.0) # outside 220px hammer swing
	enemy_container.add_child(m2)
	m2.call(&"setup", brute_data, false)
	await process_frame
	var m2_id: int = m2.get_instance_id()
	_damage_log.clear()
	_kills = 0
	hammer.call(&"_perform_hammer_slam", Vector2.RIGHT)

	var debris_nodes: Array[Node] = get_nodes_in_group(&"hammer_debris")
	_assert(debris_nodes.size() == 1, "10: One-shot kill spawns 1 HammerDebris (got=%d)" % debris_nodes.size())
	if debris_nodes.size() >= 1:
		_assert(not debris_nodes[0].is_in_group(&"enemies"), "10: HammerDebris is NOT in enemies group")
	else:
		_assert(false, "10: HammerDebris is NOT in enemies group (skipped: none spawned)")
	for f in range(40):
		await physics_frame
	var m2_hit_by_blast: bool = false
	for d in _damage_log:
		if int(d["target_id"]) == m2_id and StringName(d["source"]) == &"bowling_blast":
			m2_hit_by_blast = true
	_assert(m2_hit_by_blast, "10: Debris hit out-of-range m2 (260px) with bowling_blast")
	_assert(_kills == 2, "10: Exactly 2 kills settled for m1 + m2 (got=%d)" % _kills)
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: Debris exploded and cleaned up")

	# Elite survives first hit -> live bowling launch, NO debris spawned
	_clear_arena(main_node)
	var el: Node2D = enemy_packed.instantiate() as Node2D
	el.position = Vector2(120.0, 0.0)
	enemy_container.add_child(el)
	el.call(&"setup", brute_data, true)
	hammer.call(&"_perform_hammer_slam", Vector2.RIGHT)
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: Surviving elite uses live launch, spawns NO debris")

	# Toggle off disables debris
	_clear_arena(main_node)
	gs.set("hammer_debris_enabled", false)
	var m_off: Node2D = enemy_packed.instantiate() as Node2D
	m_off.position = Vector2(120.0, 0.0)
	enemy_container.add_child(m_off)
	m_off.call(&"setup", brute_data, false)
	hammer.call(&"_perform_hammer_slam", Vector2.RIGHT)
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: hammer_debris_enabled=false disables debris spawn")
	gs.set("hammer_debris_enabled", true)

	# Wall collision explodes debris once & cleans up
	_clear_arena(main_node)
	var debris_packed: PackedScene = load("res://scenes/player/weapons/HammerDebris.tscn") as PackedScene
	var dw: Node2D = debris_packed.instantiate() as Node2D
	dw.position = Vector2(860.0, 0.0)
	main_node.get_node("ProjectilesContainer").add_child(dw)
	dw.call(&"setup", Vector2.RIGHT * 780.0, 48.0, 125.0, 0, Color("#FF2E54"), 16.0)
	for f in range(12):
		await physics_frame
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: Debris hitting wall explodes and frees")

	# Boss collision deals bowling_blast once, no error
	_clear_arena(main_node)
	var boss_packed: PackedScene = load("res://scenes/enemies/Boss.tscn") as PackedScene
	var b_test: Node2D = boss_packed.instantiate() as Node2D
	b_test.position = Vector2(260.0, 0.0)
	enemy_container.add_child(b_test)
	await process_frame
	var b_id: int = b_test.get_instance_id()
	var b_hp0: float = float(b_test.get("hp"))
	_damage_log.clear()
	var db: Node2D = debris_packed.instantiate() as Node2D
	db.position = Vector2(120.0, 0.0)
	main_node.get_node("ProjectilesContainer").add_child(db)
	db.call(&"setup", Vector2.RIGHT * 780.0, 48.0, 125.0, 0, Color("#FF2E54"), 16.0)
	for f in range(25):
		await physics_frame
	var b_hits: int = 0
	for d in _damage_log:
		if int(d["target_id"]) == b_id and StringName(d["source"]) == &"bowling_blast":
			b_hits += 1
	_assert(b_hits == 1 and float(b_test.get("hp")) < b_hp0 - 40.0, "10: Debris hitting Boss deals single bowling_blast hit (hits=%d)" % b_hits)
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: Debris hitting Boss frees cleanly")

	# Wave clear cleans lingering debris
	var d_clean: Node2D = debris_packed.instantiate() as Node2D
	d_clean.position = Vector2(0.0, 200.0)
	main_node.get_node("ProjectilesContainer").add_child(d_clean)
	d_clean.call(&"setup", Vector2.DOWN * 400.0, 48.0, 125.0, 0, Color("#FF2E54"), 16.0)
	bus.wave_cleared.emit(2)
	await process_frame
	_assert(get_nodes_in_group(&"hammer_debris").is_empty(), "10: Wave clear cleans hammer_debris")
	intermission_ui.get_node("Overlay").visible = false
	gs.set("is_intermission", false)
	rp_form.set("crit_chance_bonus", orig_crit)

	# =========================================================
	# 11: Wave 4/5 Burst Spawner Rules
	# =========================================================
	print("--- [11] Wave 4/5 Burst Spawner ---")
	gs.call(&"reset_run")
	_clear_arena(main_node)
	gs.set("enable_late_wave_bursts", true)
	spawner.call(&"set_spawn_seed", 17)
	spawner.call(&"start_wave", 1, gs.call(&"make_balanced_port", "W1", "安全"))
	_assert((spawner.get("_late_events") as Array).is_empty(), "11: Wave 1 unaffected (no late events)")
	spawner.call(&"start_wave", 3, gs.call(&"make_balanced_port", "W3", "安全"))
	_assert((spawner.get("_late_events") as Array).is_empty(), "11: Wave 3 unaffected (no late events)")

	# Pure blue port in W5 emits 100% Tracer (zero cross-color)
	var pure_blue: Resource = load("res://resources/ports/PortNodeData.gd").new()
	pure_blue.set("port_name", "纯蓝测试")
	pure_blue.set("red_ratio", 0.0)
	pure_blue.set("blue_ratio", 1.0)
	pure_blue.set("purple_ratio", 0.0)
	pure_blue.set("danger_level", "高危")
	pure_blue.set("spawn_rate_mult", 1.0)
	pure_blue.set("affix_id", &"none")
	pure_blue.set("extra_elites", 0)
	player.global_position = Vector2.ZERO
	spawner.call(&"set_spawn_seed", 31)
	spawner.call(&"start_wave", 5, pure_blue)
	_assert((spawner.get("_late_events") as Array).size() == 7, "11: Wave 5 has 7 structured burst events")
	var all_blue_ok: bool = true
	var all_safe_dist: bool = true
	for i in range(60):
		spawner.call(&"_process", 0.95)
		for entry in spawner.get("_pending_spawns"):
			var ed: Resource = entry["data"]
			if int(ed.get("color_type")) != 2:
				all_blue_ok = false
			if (entry["pos"] as Vector2).distance_to(player.global_position) < 279.0:
				all_safe_dist = false
	_assert(all_blue_ok, "11: Pure blue W5 burst wave spawns 100% Tracer (zero cross-color)")
	_assert(all_safe_dist, "11: All W5 spawn telegraphs >= 280px from player")

	# High-bounty port in W4 preserves all elites (base 1 + extra 2 = 3)
	var hb_port: Resource = load("res://resources/ports/PortNodeData.gd").new()
	hb_port.set("port_name", "高危悬赏W4")
	hb_port.set("red_ratio", 0.34)
	hb_port.set("blue_ratio", 0.33)
	hb_port.set("purple_ratio", 0.33)
	hb_port.set("danger_level", "高危")
	hb_port.set("spawn_rate_mult", 1.1)
	hb_port.set("affix_id", &"high_bounty")
	hb_port.set("extra_elites", 2)
	_clear_arena(main_node)
	spawner.call(&"set_spawn_seed", 17)
	spawner.call(&"start_wave", 4, hb_port)
	var elites_queued: int = 0
	for i in range(60):
		spawner.call(&"_process", 0.9)
		for en in spawner.get("_pending_spawns"):
			if bool(en.get("elite", false)):
				elites_queued += 1
	var elites_alive: int = 0
	for e in get_nodes_in_group(&"enemies"):
		if is_instance_valid(e) and bool(e.get("is_elite")):
			elites_alive += 1
	_assert((elites_alive + elites_queued) >= 3, "11: High-bounty W4 spawns all planned elites (alive=%d queued=%d)" % [elites_alive, elites_queued])

	# stop_wave clears pending spawns & late events
	spawner.call(&"stop_wave")
	_assert((spawner.get("_pending_spawns") as Array).is_empty() and (spawner.get("_late_events") as Array).is_empty(), "11: stop_wave clears pending spawns and late events")

	print("=== P2 FEATURES SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	quit(0 if _failures.is_empty() else 1)
