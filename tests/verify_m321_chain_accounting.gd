extends SceneTree

# M3.2.1 P0-02 Detonation Chain Accounting Verification
# Covers: all-miss, all-hit, miss-then-hit, hit-then-miss, overlapping dual chains,
# multi-hop multi-kill counted once, and wave-clear / restart cleanup.

var _gs: Node = null
var _bus: Node = null
var _checks: int = 0
var _failures: Array[String] = []

var _starts: int = 0
var _kills: int = 0
var _dmg: float = 0.0
var _hits_map: Dictionary = {}
var _dmg_events: Array[Dictionary] = []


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


func _reset_counters() -> void:
	_starts = 0
	_kills = 0
	_dmg = 0.0
	_hits_map.clear()
	_dmg_events.clear()


func _clear_arena(m: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in m.get_node("ProjectilesContainer").get_children(): c.free()
	for c in m.get_node("VFXContainer").get_children(): c.free()


func _spawn_frag(m: Node2D, pos: Vector2, color_type: int) -> Node2D:
	var f: Node2D = (load("res://scenes/objects/DataFragment.tscn") as PackedScene).instantiate() as Node2D
	f.position = pos
	m.get_node("FragmentsContainer").add_child(f)
	f.call(&"setup", color_type, 1, Vector2.ZERO, false)
	if f.get("_active_tween") != null:
		(f.get("_active_tween") as Tween).kill()
	f.set("is_ejecting", false)
	f.set("is_pickup_locked", false)
	f.global_position = pos
	return f


func _prep_main() -> Node2D:
	_gs.call(&"reset_run")
	if current_scene != null:
		current_scene.free()
	var m: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(m)
	current_scene = m
	m.get_node("TestSpawner").call(&"stop_wave")
	var p: Node2D = m.get_node("Player") as Node2D
	p.global_position = Vector2.ZERO
	p.set("_detonate_cd_timer", 0.0)
	var wm: Node2D = p.get_node("WeaponMount") as Node2D
	if wm.get_child_count() > 0:
		wm.get_child(0).set("_cooldown", 99.0)
		wm.get_child(0).set_process(false)
	_clear_arena(m)
	_reset_counters()
	return m


func _run() -> void:
	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	_bus.enemy_killed.connect(func(_e: Node2D, _c: int, s: StringName) -> void:
		if s == &"explosion":
			_kills += 1
	)
	_bus.damage_dealt.connect(func(_e: Node2D, d: float, s: StringName) -> void:
		if s == &"explosion":
			_dmg += d
			var cid: int = int(_gs.get("active_explosion_chain_id"))
			_dmg_events.append({"cid": cid, "dmg": d})
			if cid > 0:
				_hits_map[cid] = true
	)
	_bus.fragment_chain_exploded.connect(func(idx: int, _pos: Vector2) -> void:
		if idx == 1:
			_starts += 1
	)

	print("=== M3.2.1 CHAIN ACCOUNTING VERIFICATION START ===")

	# 1. All-miss (2 empty detonations -> eff_det == 0)
	var m: Node2D = _prep_main()
	var p: Node2D = m.get_node("Player") as Node2D
	await _wait_frames(2)
	_spawn_frag(m, Vector2(180, 0), 2)
	p.call(&"try_detonate")
	await _wait_frames(4)
	p.set("_detonate_cd_timer", 0.0)
	_spawn_frag(m, Vector2(180, 0), 1)
	p.call(&"try_detonate")
	await _wait_frames(4)
	_assert(_starts == 2 and _hits_map.size() == 0 and _kills == 0, "All-miss: starts=2 eff_det=0 kills=0 (got starts=%d eff=%d kills=%d)" % [_starts, _hits_map.size(), _kills])

	# 2. All-hit (2 hitting detonations -> eff_det == 2)
	m = _prep_main()
	p = m.get_node("Player") as Node2D
	var sp: Node2D = m.get_node("TestSpawner") as Node2D
	await _wait_frames(2)
	_spawn_frag(m, Vector2(180, 0), 2)
	sp.call(&"_spawn_enemy_immediate", Vector2(185, 0), sp.ENEMY_BRUTE_DATA, false)
	p.call(&"try_detonate")
	await _wait_frames(4)
	p.set("_detonate_cd_timer", 0.0)
	_spawn_frag(m, Vector2(180, 0), 1)
	sp.call(&"_spawn_enemy_immediate", Vector2(185, 0), sp.ENEMY_BRUTE_DATA, false)
	p.call(&"try_detonate")
	await _wait_frames(4)
	_assert(_starts == 2 and _hits_map.size() == 2 and _kills == 2, "All-hit: starts=2 eff_det=2 kills=2 (got starts=%d eff=%d kills=%d)" % [_starts, _hits_map.size(), _kills])

	# 3. Miss then hit (eff_det == 1)
	m = _prep_main()
	p = m.get_node("Player") as Node2D
	sp = m.get_node("TestSpawner") as Node2D
	await _wait_frames(2)
	_spawn_frag(m, Vector2(180, 0), 2)
	p.call(&"try_detonate")
	await _wait_frames(4)
	p.set("_detonate_cd_timer", 0.0)
	_spawn_frag(m, Vector2(180, 0), 2)
	sp.call(&"_spawn_enemy_immediate", Vector2(182, 0), sp.ENEMY_BRUTE_DATA, false)
	p.call(&"try_detonate")
	await _wait_frames(4)
	_assert(_starts == 2 and _hits_map.size() == 1 and _kills == 1, "Miss-then-hit: starts=2 eff_det=1 kills=1 (got starts=%d eff=%d kills=%d map=%s)" % [_starts, _hits_map.size(), _kills, str(_hits_map)])

	# 4. Hit then miss (eff_det == 1)
	m = _prep_main()
	p = m.get_node("Player") as Node2D
	sp = m.get_node("TestSpawner") as Node2D
	await _wait_frames(2)
	_spawn_frag(m, Vector2(180, 0), 2)
	sp.call(&"_spawn_enemy_immediate", Vector2(182, 0), sp.ENEMY_BRUTE_DATA, false)
	p.call(&"try_detonate")
	await _wait_frames(4)
	p.set("_detonate_cd_timer", 0.0)
	_spawn_frag(m, Vector2(180, 0), 1)
	p.call(&"try_detonate")
	await _wait_frames(4)
	_assert(_starts == 2 and _hits_map.size() == 1 and _kills == 1, "Hit-then-miss: starts=2 eff_det=1 kills=1 (got starts=%d eff=%d kills=%d map=%s)" % [_starts, _hits_map.size(), _kills, str(_hits_map)])

	# 5. Overlapping dual chains (chain A misses on hop 1, hits on hop 3; chain B hits immediately -> both IDs tracked independently!)
	m = _prep_main()
	p = m.get_node("Player") as Node2D
	sp = m.get_node("TestSpawner") as Node2D
	await _wait_frames(2)
	_spawn_frag(m, Vector2(120, 0), 2)
	_spawn_frag(m, Vector2(260, 0), 2)
	_spawn_frag(m, Vector2(400, 0), 2)
	sp.call(&"_spawn_enemy_immediate", Vector2(405, 0), sp.ENEMY_BRUTE_DATA, false)
	_spawn_frag(m, Vector2(-140, 0), 1)
	sp.call(&"_spawn_enemy_immediate", Vector2(-145, 0), sp.ENEMY_BRUTE_DATA, false)
	var cid_a: int = int(_gs.call(&"allocate_detonation_chain_id"))
	var cid_b: int = int(_gs.call(&"allocate_detonation_chain_id"))
	var fa: Node2D = m.get_node("FragmentsContainer").get_child(0) as Node2D
	var fb: Node2D = m.get_node("FragmentsContainer").get_child(3) as Node2D
	fa.call(&"trigger_detonation", {"count": 0, "chain_id": cid_a})
	await _wait_frames(2)
	fb.call(&"trigger_detonation", {"count": 0, "chain_id": cid_b})
	await _wait_frames(30)
	_assert(_starts == 2 and _hits_map.size() == 2 and _hits_map.has(cid_a) and _hits_map.has(cid_b) and _kills == 2, "Overlapping dual chains: both independent IDs recorded (map=%s kills=%d)" % [str(_hits_map), _kills])

	# 6. Single chain with multi-hop & multi-kill counted as EXACTLY 1 effective detonation
	m = _prep_main()
	p = m.get_node("Player") as Node2D
	sp = m.get_node("TestSpawner") as Node2D
	await _wait_frames(2)
	for x in [120, 260, 400, 540]:
		_spawn_frag(m, Vector2(x, 0), 2)
	sp.call(&"_spawn_enemy_immediate", Vector2(125, 0), sp.ENEMY_BRUTE_DATA, false)
	sp.call(&"_spawn_enemy_immediate", Vector2(405, 0), sp.ENEMY_BRUTE_DATA, false)
	sp.call(&"_spawn_enemy_immediate", Vector2(545, 0), sp.ENEMY_BRUTE_DATA, false)
	p.call(&"try_detonate")
	await _wait_frames(40)
	_assert(_starts == 1 and _hits_map.size() == 1 and _kills == 3, "Multi-hop multi-kill counted once: starts=1 eff_det=1 kills=3 (got starts=%d eff=%d kills=%d)" % [_starts, _hits_map.size(), _kills])

	# 7. Wave-clear / reset clears active_explosion_chain_id and produces zero lingering hits
	_assert(int(_gs.get("active_explosion_chain_id")) == 0, "active_explosion_chain_id returns to 0 after detonation completes")
	_gs.call(&"reset_run")
	_assert(int(_gs.get("active_explosion_chain_id")) == 0, "active_explosion_chain_id == 0 after reset_run()")

	print("=== M3.2.1 CHAIN ACCOUNTING SUMMARY: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _failures.is_empty() else 1)
