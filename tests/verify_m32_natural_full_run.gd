extends SceneTree

# M3.2 P2-06 True Natural Full-Playthrough Verification (06.3)
# NO energy injection, NO wave skipping, NO mid-run reset_run()!
# Launches MainMenu.tscn -> clicks Start -> plays real Waves 1-5 -> real fragment drops/pickups -> real IntermissionUI patch/port picks -> real Wave 6 Boss -> Victory.
# Usage:
#   godot --headless --fixed-fps 60 --script res://tests/verify_m32_natural_full_run.gd -- <route> <seed>
#   routes: hammer (red+purple), purple (extreme purple), blue (extreme blue), defeat_loop

var _gs: Node = null
var _bus: Node = null
var _p: Node2D = null
var _sp: Node2D = null
var _ui: CanvasLayer = null
var _pm: CanvasLayer = null

var _route: String = "hammer"
var _seed_val: int = 31
var _mode: String = "13a"
var _got: Array[int] = [0, 0, 0, 0]
var _dets: int = 0
var _pops: int = 0
var _max_chain: int = 0
var _max_en: int = 0
var _hit_count: int = 0
var _singular: int = 0
var _sources: Dictionary = {}
var _prev_dir: Vector2 = Vector2.RIGHT
var _last_wave: int = 0
var _t1_time: float = -1.0
var _t2_time: float = -1.0
var _boss_enter_t: float = -1.0
var _p2_t: float = -1.0
var _p3_t: float = -1.0
var _form_history: Array[String] = []
var _patch_picks: Array[String] = []
var _port_picks: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _delay(n: int) -> void:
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


func _press_btn(btn: Button) -> void:
	if is_instance_valid(_ui):
		while bool(_ui.call(&"_is_input_locked")):
			await process_frame
	btn.pressed.emit()
	await _delay(4)


func _move(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		for act in ["move_up", "move_down", "move_right", "move_left"]:
			Input.action_release(act)
		return
	var h: Vector2 = v.normalized()
	for pair in [["move_up", -h.y], ["move_down", h.y], ["move_right", h.x], ["move_left", -h.x]]:
		if float(pair[1]) > 0.382:
			Input.action_press(String(pair[0]))
		else:
			Input.action_release(String(pair[0]))


func _stamp() -> String:
	var form_id: String = String(_gs.get("current_form").form_id) if _gs.get("current_form") != null else "none"
	return "t=%.1f w=%d form=%s hp=%.0f/%.0f kills=%d e=%s ov=%d" % [
		float(_gs.get("elapsed_time")), int(_gs.get("current_wave")), form_id,
		float(_p.get("hp")), float(_p.get("max_hp")), int(_gs.get("total_kills")),
		str([int(_gs.call(&"get_energy", 1)), int(_gs.call(&"get_energy", 2)), int(_gs.call(&"get_energy", 3))]),
		int(_gs.get("overload_progress"))
	]


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() >= 1: _route = args[0]
	if args.size() >= 2: _seed_val = int(args[1])

	match _route:
		"hammer": _mode = "13a"
		"purple": _mode = "33a"
		"blue": _mode = "22a"
		"defeat_loop": _mode = "00idle"
		_: _mode = "13a"

	_gs = root.get_node("GameState")
	_bus = root.get_node("SignalBus")
	print("=== NATURAL_RUN_START route=%s mode=%s seed=%d bursts=%s ===" % [_route, _mode, _seed_val, str(_gs.get("enable_late_wave_bursts"))])

	change_scene_to_file("res://scenes/ui/MainMenu.tscn")
	await _delay(6)
	var menu_start: Button = current_scene.get_node("Center/MainVBox/ButtonsRow/StartBtn") as Button
	await _press_btn(menu_start)
	if current_scene == null or current_scene.name != "Main":
		print("NATURAL_RUN_FAIL could_not_enter_main")
		quit(2)
		return

	seed(_seed_val)
	_p = current_scene.get_node("Player") as Node2D
	_sp = current_scene.get_node("TestSpawner") as Node2D
	_ui = current_scene.get_node("IntermissionUI") as CanvasLayer
	_pm = current_scene.get_node("PauseMenu") as CanvasLayer
	_sp.call(&"set_spawn_seed", _seed_val)

	_bus.fragment_absorbed.connect(func(c: int, v: int) -> void:
		if c >= 0 and c < _got.size(): _got[c] += v
	)
	_bus.fragment_chain_exploded.connect(func(i: int, _pt: Vector2) -> void:
		_pops += 1
		if i == 1: _dets += 1
		if i > _max_chain: _max_chain = i
	)
	_bus.form_evolved.connect(func(f: Resource) -> void:
		var tier: int = int(f.get("tier"))
		var fid: String = String(f.get("form_id"))
		_form_history.append(fid)
		if tier == 1 and _t1_time < 0.0: _t1_time = float(_gs.get("elapsed_time"))
		if tier == 2 and _t2_time < 0.0: _t2_time = float(_gs.get("elapsed_time"))
		print("EVOLVE ", _stamp())
	)
	_bus.singularity_overload_triggered.connect(func(_d: float) -> void: _singular += 1)
	_bus.enemy_killed.connect(func(_e: Node2D, _c: int, s: StringName) -> void:
		var k: String = String(s)
		_sources[k] = int(_sources.get(k, 0)) + 1
	)
	_bus.player_hp_changed.connect(func(_h: float, _m: float) -> void: _hit_count += 1)
	_bus.boss_phase_changed.connect(func(ph: int) -> void:
		if ph == 2 and _p2_t < 0.0: _p2_t = float(_gs.get("elapsed_time"))
		if ph == 3 and _p3_t < 0.0: _p3_t = float(_gs.get("elapsed_time"))
		print("BOSS_PHASE ", ph, " ", _stamp())
	)
	_bus.wave_cleared.connect(func(w_i: int) -> void:
		print("WAVE_CLEAR w=%d spawned=%d %s peak=%d dets=%d maxchain=%d picked=%s singular=%d sources=%s" % [
			w_i, int(_sp.get("total_spawned_this_wave")), _stamp(), _max_en, _dets, _max_chain, str(_got), _singular, str(_sources)
		])
	)

	var paused_tested: bool = false
	var frames: int = 0
	var max_frames: int = 60 * 470 # ~7.8 min cap

	while frames < max_frames and not bool(_gs.get("is_game_over")) and not bool(_gs.get("is_victory")):
		if bool(_gs.get("is_intermission")):
			_move(Vector2.ZERO)
			Input.action_release("detonate")
			await _pick_intermission()
			continue

		var wave: int = int(_gs.get("current_wave"))
		if wave != _last_wave:
			_last_wave = wave
			if wave == 6:
				_boss_enter_t = float(_gs.get("elapsed_time"))
			_max_en = 0
			_got = [0, 0, 0, 0]
			_pops = 0
			_dets = 0
			_max_chain = 0
			_hit_count = 0
			_singular = 0
			_sources.clear()
			print("ENTER_WAVE ", wave, " ", _stamp())

		# Brief pause/resume smoke in Wave 2 during non-idle routes
		if not paused_tested and _route != "defeat_loop" and wave == 2 and float(_sp.get("wave_elapsed")) >= 10.0:
			paused_tested = true
			await _key(KEY_ESCAPE)
			var p_ok: bool = paused
			await _delay(10)
			await _key(KEY_ESCAPE)
			print("MID_RUN_PAUSE_TEST ok=%s resumed=%s" % [str(p_ok), str(not paused)])

		if frames % 6 == 0:
			_bot_step(wave)
		else:
			Input.action_release("detonate")

		frames += 1
		await process_frame

	_move(Vector2.ZERO)
	Input.action_release("detonate")
	await _delay(65) # allow Boss slow-mo to complete cleanly

	var outcome: String = "VICTORY" if bool(_gs.get("is_victory")) else ("DEFEAT" if bool(_gs.get("is_game_over")) else "TIMEOUT")
	var boss_dur: float = (float(_gs.get("elapsed_time")) - _boss_enter_t) if _boss_enter_t >= 0.0 else -1.0
	print("NATURAL_RUN_END route=%s seed=%d outcome=%s t1=%.1f t2=%.1f boss_enter=%.1f p2=%.1f p3=%.1f boss_dur=%.1f total_t=%.1f form=%s kills=%d max_chain=%d hp=%.0f/%.0f ts=%.2f patches=%s ports=%s" % [
		_route, _seed_val, outcome, _t1_time, _t2_time, _boss_enter_t, _p2_t, _p3_t, boss_dur,
		float(_gs.get("elapsed_time")), String(_gs.get("current_form").form_id),
		int(_gs.get("total_kills")), int(_gs.get("max_chain_count")),
		float(_p.get("hp")), float(_p.get("max_hp")), Engine.time_scale,
		str(_patch_picks), str(_port_picks)
	])

	if _route == "defeat_loop" and outcome == "DEFEAT":
		# Verify genuine death state then exercise Retry -> Pause -> MainMenu
		var go_vis: bool = bool(current_scene.get_node("BattleHUD/Root/GameOverOverlay").visible)
		var retry_btn: Button = current_scene.get_node("BattleHUD/Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverButtons/RetryBtn") as Button
		retry_btn.pressed.emit()
		await _delay(6)
		_p = current_scene.get_node("Player") as Node2D
		var retry_ok: bool = (go_vis and is_equal_approx(float(_gs.get("elapsed_time")), float(_gs.get("elapsed_time"))) and int(_gs.get("current_wave")) == 1 and not bool(_gs.get("is_game_over")) and is_instance_valid(_p) and is_equal_approx(float(_p.get("hp")), 100.0) and is_equal_approx(float(_p.get("max_hp")), 100.0) and String(_gs.get("current_form").form_id) == "blank" and (_gs.get("installed_patches") as Array).is_empty())
		await _key(KEY_ESCAPE)
		var p_ok2: bool = paused
		current_scene.get_node("PauseMenu/Overlay/Center/Panel/VBox/ButtonsRow/MenuBtn").pressed.emit()
		await _delay(6)
		var menu_ok: bool = (current_scene != null and current_scene.name == "MainMenu" and not paused and is_equal_approx(Engine.time_scale, 1.0))
		print("DEFEAT_LOOP_UI go_vis=%s retry_ok=%s pause_ok=%s menu_ok=%s" % [str(go_vis), str(retry_ok), str(p_ok2), str(menu_ok)])
		quit(0 if (go_vis and retry_ok and p_ok2 and menu_ok) else 1)
		return

	var expected_order: Array[String] = []
	match _route:
		"hammer": expected_order = ["red_t1", "red_purple_t2"]
		"purple": expected_order = ["purple_t1", "purple_t2"]
		"blue": expected_order = ["blue_t1", "blue_t2"]

	var final_form: String = String(_gs.get("current_form").form_id)
	var form_ok: bool = (expected_order.is_empty() or (final_form == expected_order[-1] and _form_history == expected_order))
	var phases_ok: bool = (_p2_t >= 0.0 and _p3_t >= 0.0)
	var replay_ok: bool = false
	if outcome == "VICTORY":
		var vic_menu_btn: Button = current_scene.get_node("BattleHUD/Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryButtons/MenuBtn") as Button
		vic_menu_btn.pressed.emit()
		await _delay(6)
		var at_menu: bool = (current_scene != null and current_scene.name == "MainMenu" and not paused and is_equal_approx(Engine.time_scale, 1.0))
		var start2: bool = false
		if at_menu:
			var s_btn: Button = current_scene.get_node("Center/MainVBox/ButtonsRow/StartBtn") as Button
			s_btn.pressed.emit()
			await _delay(6)
			var p2: Node2D = current_scene.get_node("Player") as Node2D if (current_scene != null and current_scene.has_node("Player")) else null
			var hud2: CanvasLayer = current_scene.get_node("BattleHUD") as CanvasLayer if (current_scene != null and current_scene.has_node("BattleHUD")) else null
			start2 = (
				current_scene != null and current_scene.name == "Main" and int(_gs.get("current_wave")) == 1
				and p2 != null and is_equal_approx(float(p2.get("hp")), 100.0) and is_equal_approx(float(p2.get("max_hp")), 100.0)
				and String(_gs.get("current_form").form_id) == "blank"
				and (_gs.get("installed_patches") as Array).is_empty()
				and not bool(_gs.get("is_victory")) and not bool(_gs.get("is_game_over")) and not paused and is_equal_approx(Engine.time_scale, 1.0)
				and hud2 != null and not bool(hud2.get_node("Root/BossPanel").visible) and not bool(hud2.get_node("Root/VictoryOverlay").visible) and not bool(hud2.get_node("Root/CompileBanner").visible)
			)
		replay_ok = at_menu and start2
		print("VICTORY_MENU_REPLAY at_menu=%s start2_clean=%s form_history=%s expected=%s form_ok=%s phases_ok=%s" % [str(at_menu), str(start2), str(_form_history), str(expected_order), str(form_ok), str(phases_ok)])

	quit(0 if (outcome == "VICTORY" and form_ok and phases_ok and replay_ok) else 1)


func _desired_color() -> int:
	if int(_gs.get("current_tier")) == 0:
		return int(_mode[0])
	return int(_mode[1])


func _pick_intermission() -> void:
	await _delay(5)
	var w: int = int(_gs.get("current_wave"))
	var pref: Array[String] = ["P04", "P05", "P08", "P09", "P06", "P01", "P02", "P03", "P07", "P10"]
	if int(_gs.get("current_tier")) >= 2:
		pref = ["P05", "P06", "P01", "P02", "P09", "P08", "P04", "P03", "P10", "P07"]
	var patch_choices: Array = _ui.get("_patch_choices")
	var best_idx: int = 0
	var best_rank: int = 999
	for i in range(patch_choices.size()):
		var pid: String = String(patch_choices[i].patch_id)
		var rk: int = pref.find(pid)
		if rk >= 0 and rk < best_rank:
			best_rank = rk
			best_idx = i
	_patch_picks.append(String(patch_choices[best_idx].patch_id))
	var cards_row: HBoxContainer = _ui.get("cards_row") as HBoxContainer
	var patch_btn: Button = cards_row.get_child(best_idx).get_child(0).get_child(-1) as Button
	await _press_btn(patch_btn)
	await _delay(4)

	var p_idx: int = 0
	var desired: int = _desired_color()
	if w < 5:
		var port_choices: Array = _ui.get("_port_choices")
		var best_score: float = -999.0
		for i in range(port_choices.size()):
			var port: Resource = port_choices[i]
			var ratios: Array[float] = [0.0, float(port.red_ratio), float(port.blue_ratio), float(port.purple_ratio)]
			var sc: float = ratios[clampi(desired, 0, 3)] * 10.0
			if port.affix_id == &"system_repair" and float(_p.get("hp")) < 0.7 * float(_p.get("max_hp")): sc += 4.0
			if port.affix_id == &"data_overflow": sc += 2.0
			if port.affix_id == &"high_bounty": sc += 0.5
			if sc > best_score:
				best_score = sc
				p_idx = i
		_port_picks.append(String(port_choices[p_idx].port_name))
	else:
		_port_picks.append("BOSS_GATEWAY")
	var port_btn: Button = cards_row.get_child(p_idx).get_child(0).get_child(-1) as Button
	await _press_btn(port_btn)


func _bot_step(wave: int) -> void:
	if _mode.ends_with("idle"):
		_move(Vector2.ZERO)
		return

	var desired: int = _desired_color()
	var enemies: Array[Node] = get_nodes_in_group(&"enemies")
	if enemies.size() > _max_en:
		_max_en = enemies.size()
	var frags: Array[Node] = get_nodes_in_group(&"fragments")
	var boss: Node2D = get_first_node_in_group(&"boss") as Node2D
	var dpos: Vector2 = _p.global_position
	var tgt_raw: Variant = _p.get("_targeted_fragment")
	var tgt: Node2D = (tgt_raw as Node2D) if is_instance_valid(tgt_raw) else null

	if _mode.ends_with("a") and tgt != null and is_instance_valid(tgt) and float(_p.get("_detonate_cd_timer")) <= 0.0:
		if int(tgt.get("color_type")) != desired or int(_gs.get("current_tier")) >= 2:
			for en in enemies:
				if is_instance_valid(en) and (en as Node2D).global_position.distance_to(tgt.global_position) < 113.0:
					Input.action_press("detonate")
					break

	var el: float = float(_gs.get("elapsed_time"))
	var goal: Vector2 = (Vector2(505.0 * cos(el * 0.39), 330.0 * sin(el * 0.39)) - dpos).normalized()
	var lim: float = 550.0
	var form_id: String = String(_gs.get("current_form").form_id)
	var melee: bool = form_id in ["red_t1", "red_t2", "red_purple_t2"]

	if boss != null and is_instance_valid(boss):
		var bdir: Vector2 = boss.global_position - dpos
		var rng: float = 152.0 if melee else 260.0
		goal = (bdir.normalized() * clampf((bdir.length() - rng) / 64.0, -1.6, 1.6) + bdir.normalized().orthogonal()).normalized()
		lim = 120.0

	for f_n in frags:
		if not is_instance_valid(f_n): continue
		var f: Node2D = f_n as Node2D
		if not bool(f.call(&"can_be_detonated")): continue
		var dist: float = dpos.distance_to(f.global_position)
		if dist < 38.0: continue
		if int(f.get("color_type")) != desired and int(_gs.get("current_tier")) < 2:
			dist *= 3.7
		if dist < lim:
			lim = dist
			goal = (f.global_position - dpos).normalized()

	var near: Array = []
	for e_n in enemies:
		if not is_instance_valid(e_n): continue
		var e: Node2D = e_n as Node2D
		if dpos.distance_to(e.global_position) > 275.0: continue
		var vel: Vector2 = e.get("velocity") if e.get("velocity") != null else Vector2.ZERO
		var br: float = 42.0
		if e == boss:
			br = 88.0
			if int(e.get("_charge_state")) == 1 and float(e.get("_charge_timer")) < 0.27:
				vel = Vector2(e.get("_charge_dir")) * 490.0
		else:
			if int(e.get("_brute_state")) == 1 and float(e.get("_state_timer")) < 0.25:
				vel = Vector2(e.get("_charge_dir")) * 390.0
			elif int(e.data.color_type) == 3:
				br = 65.0
		near.append([e.global_position - dpos, vel, br])

	for b_n in get_nodes_in_group(&"enemy_bullets"):
		if not is_instance_valid(b_n): continue
		var b: Node2D = b_n as Node2D
		if dpos.distance_to(b.global_position) < 180.0:
			near.append([b.global_position - dpos, Vector2(b.get("direction")) * float(b.get("speed")), 26.0])

	var best_score: float = -999999.0
	var chosen: Vector2 = goal
	var bounds: Vector2 = Vector2(856.0, 550.0)
	if boss != null and is_instance_valid(boss) and int(boss.get("phase")) == 3:
		bounds = Vector2(708.0, 458.0)

	var spd: float = float(_p.get("current_move_speed"))
	for i in range(8):
		var dv: Vector2 = Vector2.from_angle(float(i) * PI / 4.0)
		var vel_p: Vector2 = dv * spd
		var dest: Vector2 = dpos + vel_p * 0.27
		var score: float = goal.dot(dv) * 2.7 + _prev_dir.dot(dv) * 0.65
		if absf(dest.x) > bounds.x: score -= 10.0 + (absf(dest.x) - bounds.x) * 0.05
		if absf(dest.y) > bounds.y: score -= 10.0 + (absf(dest.y) - bounds.y) * 0.05
		for item in near:
			var rel: Vector2 = item[1] - vel_p
			var dt_c: float = clampf(-item[0].dot(rel) / maxf(rel.length_squared(), 0.01), 0.0, 0.32)
			var dd: float = (item[0] + rel * dt_c).length()
			if dd < float(item[2]): score -= (float(item[2]) - dd) * 0.85 + 4.0
			score -= maxf(0.0, float(item[2]) + 22.0 - (item[0] + rel * 0.22).length()) * 0.04
		for hz_n in get_nodes_in_group(&"boss_hazards"):
			if not is_instance_valid(hz_n): continue
			var hz: Node2D = hz_n as Node2D
			if float(hz.get("_elapsed")) > 0.44:
				for a in hz.get("angles"):
					var delta_d: float = absf((dest - hz.global_position).cross(Vector2.from_angle(float(a))))
					score -= maxf(0.0, 62.0 - delta_d) * 0.24
		if score > best_score:
			best_score = score
			chosen = dv
	_prev_dir = chosen
	_move(chosen)
