extends SceneTree

# [SPECIALIST_FIXTURE] Six Tier-2 Forms Real-Weapon Boss Combat Fixture + MainMenu UI Lifecycle Smoke
# NOTE: Forms are configured directly on Wave 6. Boss fights use REAL weapons & damage paths (zero manual boss.take_damage).
# This script is NOT a natural full-playthrough win proof! Use verify_m32_natural_full_run.gd for natural runs.
# Usage:
#   godot --headless --fixed-fps 60 --script res://tests/verify_six_forms_boss.gd -- --runs=5 --seed=17

const DT: float = 1.0 / 60.0
const MAX_FIGHT_TIME: float = 90.0

var _runs: int = 5
var _base_seed: int = 17
var _only_form: String = ""
var _same_seed: bool = false
var _failures: Array[String] = []
var _checks: int = 0
var _sources_seen: Dictionary = {}
var _dmg_by_source: Dictionary = {}
var _first_hit_t: float = -1.0
var _fight_t_now: float = 0.0
var _phases_seen: Dictionary = {}
var _victory_flag: bool = false
var _player_died_flag: bool = false


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	call_deferred("_run_all")


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			_runs = clampi(int(a.substr(7)), 1, 10)
		elif a.begins_with("--seed="):
			_base_seed = int(a.substr(7))
		elif a.begins_with("--form="):
			_only_form = a.substr(7)
		elif a == "--same-seed":
			_same_seed = true


func _clear_arena(main_node: Node2D) -> void:
	for grp in [&"enemies", &"enemy_bullets", &"boss_hazards", &"friendly_minions", &"fragments", &"hammer_debris"]:
		for n in get_nodes_in_group(grp):
			if is_instance_valid(n):
				n.free()
	for c in main_node.get_node("ProjectilesContainer").get_children():
		c.free()
	for c in main_node.get_node("VFXContainer").get_children():
		c.free()
	var gs: Node = root.get_node("GameState")
	gs.set("pending_friendly_minions", 0)
	gs.set("spawn_epoch", int(gs.get("spawn_epoch")) + 1)


func _fight_boss_as_form(main_node: Node2D, form_id: StringName, form_path: String, desired_dist: float, run_seed: int) -> Dictionary:
	var gs: Node = root.get_node("GameState")
	var spawner: Node2D = main_node.get_node("TestSpawner") as Node2D
	var player: Node2D = main_node.get_node("Player") as Node2D
	var arena_bg: Node2D = main_node.get_node("ArenaBackground") as Node2D

	seed(run_seed)
	gs.call(&"reset_run")
	_clear_arena(main_node)
	arena_bg.call(&"set_firewall_inset", 0.0)
	_sources_seen.clear()
	_dmg_by_source.clear()
	_first_hit_t = -1.0
	_fight_t_now = 0.0
	_phases_seen.clear()
	_victory_flag = false
	_player_died_flag = false

	var form_res: Resource = load(form_path)
	gs.set("current_wave", 6)
	gs.set("current_tier", 2)
	gs.set("current_form", form_res)
	player.set("hp", 100.0)
	player.call(&"apply_form", form_res, false)
	player.set("hp", float(player.get("max_hp")))
	player.set("_invuln_timer", 0.0)
	player.set("overload_shield", 0.0)
	player.global_position = Vector2(0.0, desired_dist - 100.0)

	spawner.set_process(false)
	spawner.call(&"set_spawn_seed", run_seed)
	spawner.call(&"start_wave", 6, gs.call(&"make_boss_port"))
	var bosses: Array[Node] = get_nodes_in_group(&"boss")
	if bosses.is_empty():
		return {"form": String(form_id), "result": "ERROR", "time": 0.0, "boss_dmg": 0.0, "p2_t": -1.0, "p3_t": -1.0, "hp_left": 0.0, "sources": []}
	var boss: Node2D = bosses[0] as Node2D
	boss.set_physics_process(false)
	player.set_process(false)
	player.set_physics_process(false)
	var wm: Node2D = player.get_node("WeaponMount") as Node2D
	for w in wm.get_children():
		w.set_process(false)

	var t: float = 0.0
	var p2_t: float = -1.0
	var p3_t: float = -1.0
	var orbit_ang: float = PI * 0.5
	var boss_start_hp: float = float(boss.get("max_hp"))
	var p_hits_by_src: Dictionary = {}
	var death_cause: String = "none"
	_phases_seen[1] = true

	while t < MAX_FIGHT_TIME:
		_fight_t_now = t
		if not is_instance_valid(boss) or bool(boss.get("is_dead")):
			_victory_flag = true
			break
		if float(player.get("hp")) <= 0.0:
			_player_died_flag = true
			break

		orbit_ang += DT * 0.9
		var safe_half: Vector2 = Vector2(900.0, 600.0) * (1.0 - float(boss.get("_firewall_inset"))) - Vector2(60.0, 60.0)
		var desired_pos: Vector2 = boss.global_position + Vector2.from_angle(orbit_ang) * desired_dist
		for h in get_nodes_in_group(&"boss_hazards"):
			if is_instance_valid(h):
				var hn: Node2D = h as Node2D
				var to_p: Vector2 = player.global_position - hn.global_position
				if to_p.length() < 90.0:
					desired_pos += (to_p.normalized() if to_p.length() > 1.0 else Vector2.RIGHT) * 140.0
		desired_pos.x = clampf(desired_pos.x, -safe_half.x, safe_half.x)
		desired_pos.y = clampf(desired_pos.y, -safe_half.y, safe_half.y)
		var to_d: Vector2 = desired_pos - player.global_position
		if to_d.length() > 2.0:
			player.global_position += to_d.normalized() * minf(float(player.get("current_move_speed")) * DT, to_d.length())

		var inv: float = float(player.get("_invuln_timer"))
		if inv > 0.0:
			player.set("_invuln_timer", maxf(inv - DT, 0.0))

		if wm.get_child_count() > 0:
			var active_w: Node = wm.get_child(wm.get_child_count() - 1)
			if is_instance_valid(active_w):
				active_w.call(&"_process", DT)

		if is_instance_valid(boss) and not bool(boss.get("is_dead")):
			boss.call(&"_physics_process", DT)
			var ph: int = int(boss.get("phase"))
			_phases_seen[ph] = true
			if ph == 2 and p2_t < 0.0: p2_t = t
			elif ph == 3 and p3_t < 0.0: p3_t = t

		for e in get_nodes_in_group(&"enemies"):
			if is_instance_valid(e) and e != boss and not bool(e.get("is_dead")):
				var hp_b_e: float = float(player.get("hp"))
				e.call(&"_physics_process", DT)
				if float(player.get("hp")) < hp_b_e - 0.01:
					var ek: String = "worm_explode" if int(e.data.color_type) == 3 else "escort_contact"
					p_hits_by_src[ek] = int(p_hits_by_src.get(ek, 0)) + 1
					if float(player.get("hp")) <= 0.0: death_cause = ek
		for b in get_nodes_in_group(&"enemy_bullets"):
			if is_instance_valid(b):
				var bn: Node2D = b as Node2D
				bn.call(&"_physics_process", DT)
				if is_instance_valid(bn) and bn.global_position.distance_to(player.global_position) <= 20.0:
					var hp_b: float = float(player.get("hp"))
					player.call(&"take_damage", float(bn.get("damage")))
					if float(player.get("hp")) < hp_b - 0.01:
						p_hits_by_src["bullet"] = int(p_hits_by_src.get("bullet", 0)) + 1
						if float(player.get("hp")) <= 0.0: death_cause = "bullet"
					bn.queue_free()
		for h in get_nodes_in_group(&"boss_hazards"):
			if is_instance_valid(h):
				var hp_bh: float = float(player.get("hp"))
				h.call(&"_process", DT)
				if float(player.get("hp")) < hp_bh - 0.01:
					p_hits_by_src["boss_laser"] = int(p_hits_by_src.get("boss_laser", 0)) + 1
					if float(player.get("hp")) <= 0.0: death_cause = "boss_laser"
		if is_instance_valid(boss) and float(boss.get("_firewall_inset")) > 0.001:
			var fw_half: Vector2 = Vector2(900.0, 600.0) * (1.0 - float(boss.get("_firewall_inset")))
			if absf(player.global_position.x) > fw_half.x or absf(player.global_position.y) > fw_half.y:
				var hp_fw: float = float(player.get("hp"))
				player.call(&"take_damage", 10.0)
				if float(player.get("hp")) < hp_fw - 0.01:
					p_hits_by_src["firewall"] = int(p_hits_by_src.get("firewall", 0)) + 1
					if float(player.get("hp")) <= 0.0: death_cause = "firewall"
		for pr in main_node.get_node("ProjectilesContainer").get_children():
			if not is_instance_valid(pr) or pr.is_in_group(&"enemy_bullets") or pr.is_in_group(&"boss_hazards"):
				continue
			if pr.has_method(&"_physics_process"): pr.call(&"_physics_process", DT)
			elif pr.has_method(&"_process"): pr.call(&"_process", DT)
		for vx in main_node.get_node("VFXContainer").get_children():
			if is_instance_valid(vx):
				if vx.is_in_group(&"friendly_minions") or vx.has_method(&"_process"):
					vx.call(&"_process", DT)

		spawner.call(&"_process", DT)

		for e in get_nodes_in_group(&"enemies"):
			if is_instance_valid(e) and e != boss and bool(e.get("is_dead")): e.free()
		for b in get_nodes_in_group(&"enemy_bullets"):
			if is_instance_valid(b) and b.is_queued_for_deletion(): b.free()
		for pr in main_node.get_node("ProjectilesContainer").get_children():
			if is_instance_valid(pr) and pr.is_queued_for_deletion(): pr.free()
		for vx in main_node.get_node("VFXContainer").get_children():
			if is_instance_valid(vx) and vx.is_queued_for_deletion(): vx.free()

		t += DT

	var end_boss_hp: float = float(boss.get("hp")) if is_instance_valid(boss) else 0.0
	var dmg_total: float = boss_start_hp - end_boss_hp
	var result_str: String = "WIN" if _victory_flag else ("DEAD" if _player_died_flag else "TIMEOUT")
	Engine.time_scale = 1.0
	return {
		"form": String(form_id),
		"seed": run_seed,
		"result": result_str,
		"time": t,
		"first_hit_t": _first_hit_t,
		"boss_dmg": dmg_total,
		"boss_hp_left": end_boss_hp,
		"p2_t": p2_t,
		"p3_t": p3_t,
		"hp_left": float(player.get("hp")),
		"sources": _sources_seen.keys(),
		"dmg_by_source": _dmg_by_source.duplicate(),
		"p_hits": p_hits_by_src,
		"death_cause": death_cause,
	}


func _run_all() -> void:
	_parse_args()
	print("=== [SPECIALIST_FIXTURE] SIX-FORM BOSS COMBAT (%d runs, base_seed=%d) + UI LIFECYCLE ===" % [_runs, _base_seed])
	var bus: Node = root.get_node("SignalBus")
	var gs: Node = root.get_node("GameState")
	bus.damage_dealt.connect(func(target: Node2D, amt: float, src: StringName) -> void:
		if is_instance_valid(target) and target.is_in_group(&"boss"):
			var k: String = String(src)
			_sources_seen[k] = int(_sources_seen.get(k, 0)) + 1
			_dmg_by_source[k] = float(_dmg_by_source.get(k, 0.0)) + amt
			if _first_hit_t < 0.0 and amt > 0.0:
				_first_hit_t = _fight_t_now
	)

	var main_node: Node2D = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as Node2D
	root.add_child(main_node)
	current_scene = main_node
	await process_frame
	await process_frame

	var forms: Array[Dictionary] = [
		{"id": &"red_t2", "path": "res://resources/forms/form_red_t2.tres", "dist": 185.0},
		{"id": &"blue_t2", "path": "res://resources/forms/form_blue_t2.tres", "dist": 330.0},
		{"id": &"purple_t2", "path": "res://resources/forms/form_purple_t2.tres", "dist": 310.0},
		{"id": &"red_blue_t2", "path": "res://resources/forms/form_red_blue_t2.tres", "dist": 290.0},
		{"id": &"red_purple_t2", "path": "res://resources/forms/form_red_purple_t2.tres", "dist": 165.0},
		{"id": &"blue_purple_t2", "path": "res://resources/forms/form_blue_purple_t2.tres", "dist": 320.0},
	]

	var win_counts: Dictionary = {}
	var active_forms: Array[Dictionary] = []
	for f in forms:
		if _only_form.is_empty() or String(f["id"]) == _only_form:
			active_forms.append(f)
	for f in active_forms:
		var fid: String = String(f["id"])
		win_counts[fid] = 0
		for r_idx in range(_runs):
			var r_seed: int = _base_seed if _same_seed else (_base_seed + r_idx * 101)
			var r: Dictionary = _fight_boss_as_form(main_node, f["id"], String(f["path"]), float(f["dist"]), r_seed)
			print("FIXTURE_RUN form=%-15s run=%d/%d seed=%d | %-7s | T=%5.1fs first=%.2fs | DMG=%6.1f BossLeft=%6.1f | P2=%5.1fs P3=%5.1fs | PlayerHP=%5.1f cause=%-12s | PHits=%s | DmgSrc=%s" % [
				fid, r_idx + 1, _runs, r_seed, String(r["result"]),
				float(r["time"]), float(r["first_hit_t"]), float(r["boss_dmg"]), float(r["boss_hp_left"]),
				float(r["p2_t"]), float(r["p3_t"]), float(r["hp_left"]), String(r["death_cause"]),
				str(r["p_hits"]), str(r["dmg_by_source"])
			])
			if String(r["result"]) == "WIN":
				win_counts[fid] = int(win_counts[fid]) + 1
			_assert(float(r["p2_t"]) >= 0.0 and float(r["first_hit_t"]) >= 0.0, "Fixture %s run %d first_hit & P2 verified" % [fid, r_idx + 1])

	print("--- [SPECIALIST_WINS] (SEPARATED from mechanism assertions) ---")
	var total_wins: int = 0
	var total_runs: int = 0
	for f in active_forms:
		var fid2: String = String(f["id"])
		total_wins += int(win_counts[fid2])
		total_runs += _runs
		print("FIXTURE_SUMMARY form=%-15s wins=%d/%d" % [fid2, int(win_counts[fid2]), _runs])
	print("SPECIALIST_WINS_TOTAL=%d/%d" % [total_wins, total_runs])

	# MainMenu / Pause / Defeat / Retry / Return UI Lifecycle Smoke (NOT a full-run proof)
	print("--- [UI_LIFECYCLE_SMOKE] MainMenu -> Start -> Pause -> Defeat -> Retry -> Menu ---")
	main_node.queue_free()
	await process_frame
	gs.call(&"reset_run")
	var menu: Control = (load("res://scenes/ui/MainMenu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await process_frame
	await process_frame
	var start_btn: Button = menu.get_node("Center/MainVBox/ButtonsRow/StartBtn") as Button
	_assert(start_btn.has_focus(), "MainMenu StartBtn grabs focus on load")
	menu.call(&"_on_start_pressed")
	await process_frame
	await process_frame
	var active_main: Node = current_scene
	_assert(active_main != null and active_main.name == "Main", "MainMenu StartBtn switches to Main.tscn")
	if active_main != null and active_main.has_node("PauseMenu"):
		var pm: CanvasLayer = active_main.get_node("PauseMenu") as CanvasLayer
		pm.call(&"open_pause")
		_assert(paused, "PauseMenu pauses gameplay")
		pm.call(&"close_pause")
		_assert(not paused, "PauseMenu resumes gameplay")
		var p_node: Node2D = active_main.get_node("Player") as Node2D
		p_node.set("_invuln_timer", 0.0)
		p_node.call(&"take_damage", 999.0)
		await process_frame
		_assert(bool(gs.get("is_game_over")) and bool(active_main.get_node("BattleHUD/Root/GameOverOverlay").visible), "Defeat shows GameOverOverlay")
		_assert(active_main.get_node("BattleHUD/Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverButtons/RetryBtn").has_focus(), "GameOver RetryBtn grabs focus")
		active_main.call(&"restart_run")
		await process_frame
		await process_frame
		_assert(not bool(gs.get("is_game_over")) and int(gs.get("current_wave")) == 1 and not paused and is_equal_approx(Engine.time_scale, 1.0), "Restart resets state cleanly")
		current_scene.call(&"return_to_main_menu")
		await process_frame
		await process_frame
		_assert(current_scene != null and current_scene.name == "MainMenu", "Return to MainMenu succeeds")

	print("=== [MECHANISM_ASSERTIONS] SIX-FORM FIXTURE & UI SMOKE: %d checks, %d failures ===" % [_checks, _failures.size()])
	Engine.time_scale = 1.0
	paused = false
	quit(0 if _failures.is_empty() else 1)
