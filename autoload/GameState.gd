extends Node

enum CodeColor { WHITE, RED, BLUE, PURPLE }

const COLOR_BG: Color = Color("#0B0F19")
const COLOR_GRID: Color = Color("#151D30")
const COLOR_WHITE: Color = Color("#F0F6FF")
const COLOR_RED: Color = Color("#FF2E54")
const COLOR_BLUE: Color = Color("#00E5FF")
const COLOR_PURPLE: Color = Color("#B833FF")

const TIER1_THRESHOLD: int = 15
const TIER2_THRESHOLD: int = 30
const OVERLOAD_SINGULARITY_THRESHOLD: int = 35
const SINGULARITY_OVERCLOCK_DURATION: float = 6.0
const FRAGMENT_CHAIN_RADIUS: float = 160.0
const ARENA_HALF_SIZE: Vector2 = Vector2(900.0, 600.0)
const MAX_ENEMIES: int = 70
const MAX_WAVES: int = 6

const WAVE_CONFIGS: Array[Dictionary] = [
	{"wave": 1, "duration": 35.0, "max_enemies": 25, "base_elites": 0, "is_boss": false},
	{"wave": 2, "duration": 45.0, "max_enemies": 35, "base_elites": 0, "is_boss": false},
	{"wave": 3, "duration": 50.0, "max_enemies": 45, "base_elites": 1, "is_boss": false},
	{"wave": 4, "duration": 55.0, "max_enemies": 55, "base_elites": 1, "is_boss": false},
	{"wave": 5, "duration": 60.0, "max_enemies": 70, "base_elites": 2, "is_boss": false},
	{"wave": 6, "duration": 0.0, "max_enemies": 24, "base_elites": 0, "is_boss": true},
]

const FORM_PATHS: Dictionary = {
	&"blank": "res://resources/forms/form_blank.tres",
	&"red_t1": "res://resources/forms/form_red_t1.tres",
	&"blue_t1": "res://resources/forms/form_blue_t1.tres",
	&"purple_t1": "res://resources/forms/form_purple_t1.tres",
	&"red_t2": "res://resources/forms/form_red_t2.tres",
	&"blue_t2": "res://resources/forms/form_blue_t2.tres",
	&"purple_t2": "res://resources/forms/form_purple_t2.tres",
	&"red_blue_t2": "res://resources/forms/form_red_blue_t2.tres",
	&"red_purple_t2": "res://resources/forms/form_red_purple_t2.tres",
	&"blue_purple_t2": "res://resources/forms/form_blue_purple_t2.tres",
}

var energy_counts: Dictionary = {
	CodeColor.RED: 0,
	CodeColor.BLUE: 0,
	CodeColor.PURPLE: 0,
}

var current_wave: int = 1
var current_tier: int = 0
var primary_color: int = CodeColor.WHITE
var current_form: EvolutionFormData = null
var overload_progress: int = 0
var total_kills: int = 0
var max_chain_count: int = 0
var elapsed_time: float = 0.0
var is_game_over: bool = false
var is_intermission: bool = false
var is_victory: bool = false
var pending_friendly_minions: int = 0
var spawn_epoch: int = 0
var pending_singularity_burst: bool = false

## P2 独立特性开关（方便 A/B 对照与单独回退）
var chain_preview_enabled: bool = true
var hammer_debris_enabled: bool = true
# 02.7: 在候选 C 的 W5 解围收益达到正式判据前，默认保留原连续节奏 A
var enable_late_wave_bursts: bool = false

# 独立起爆链 ID 跟踪（仅供观测/统计，不改变战斗伤害与信号顺序）
var _detonation_chain_seq: int = 0
var active_explosion_chain_id: int = 0

var _energy_reach_seq: int = 0
var _energy_last_reach_order: Dictionary = {
	CodeColor.RED: 0,
	CodeColor.BLUE: 0,
	CodeColor.PURPLE: 0,
}

var active_port: PortNodeData = null
var installed_patches: Array[PatchData] = []
var patch_stacks: Dictionary = {}
var next_patch_choice_count: int = 3

var _forms: Dictionary = {}
var _patch_catalog: Array[PatchData] = []


func _ready() -> void:
	_load_forms()
	_build_patch_catalog()
	SignalBus.fragment_absorbed.connect(_on_fragment_absorbed)
	SignalBus.fragment_chain_exploded.connect(_on_fragment_chain_exploded)
	SignalBus.enemy_killed.connect(_on_enemy_killed)
	SignalBus.player_died.connect(_on_player_died)
	reset_run()


func _process(delta: float) -> void:
	if not is_game_over and not is_intermission and not is_victory:
		elapsed_time += delta


func _load_forms() -> void:
	if not _forms.is_empty():
		return
	for key in FORM_PATHS.keys():
		var res: EvolutionFormData = load(String(FORM_PATHS[key])) as EvolutionFormData
		if res != null:
			_forms[key] = res


func _build_patch_catalog() -> void:
	if not _patch_catalog.is_empty():
		return
	var defs: Array[Dictionary] = [
		{"id": &"P01", "name": "高能爆破协议", "desc": "碎片引爆基础伤害 +40%，爆炸半径 +20%", "tag": "爆破流", "col": COLOR_RED},
		{"id": &"P02", "name": "连锁共振器", "desc": "同色连锁传导半径 +35%，每次连锁伤害递增 +8%", "tag": "爆破清屏", "col": COLOR_RED},
		{"id": &"P03", "name": "碎片回收脚本", "desc": "单次连锁引爆 ≥4 颗碎片时恢复 3 HP", "tag": "爆破续航", "col": Color("#7BFFB2")},
		{"id": &"P04", "name": "快速编译指令", "desc": "形态进化所需能量阈值降低 20%", "tag": "速变成型", "col": COLOR_WHITE},
		{"id": &"P05", "name": "超频驱动器", "desc": "移动速度 +15%，主武器攻击速度 +15%", "tag": "泛用机动", "col": COLOR_BLUE},
		{"id": &"P06", "name": "内存扩容芯片", "desc": "最大生命值 +25，并立即恢复等量生命", "tag": "生存容错", "col": Color("#7BFFB2")},
		{"id": &"P07", "name": "缓存延长器", "desc": "地面数据碎片存活时间 +10 秒", "tag": "控球囤爆", "col": COLOR_PURPLE},
		{"id": &"P08", "name": "精准磁力过滤", "desc": "进化后同色碎片拾取半径翻倍（150px）；满阶后全色 +40%（105px）", "tag": "纯色提纯", "col": COLOR_BLUE},
		{"id": &"P09", "name": "不稳定代码", "desc": "主武器击杀敌人有 15% 概率额外掉 1 颗随机色碎片", "tag": "资源爆发", "col": COLOR_PURPLE},
		{"id": &"P10", "name": "热插拔冷却", "desc": "引爆技能冷却时间减少 35%（基于当前基础值）", "tag": "高频爆破", "col": Color("#FFD166")},
	]
	for d in defs:
		var p: PatchData = PatchData.new()
		p.patch_id = d["id"]
		p.display_name = d["name"]
		p.description = d["desc"]
		p.tag = d["tag"]
		p.accent_color = d["col"]
		_patch_catalog.append(p)


func reset_run() -> void:
	Engine.time_scale = 1.0
	_load_forms()
	_build_patch_catalog()
	energy_counts[CodeColor.RED] = 0
	energy_counts[CodeColor.BLUE] = 0
	energy_counts[CodeColor.PURPLE] = 0
	current_wave = 1
	current_tier = 0
	primary_color = CodeColor.WHITE
	overload_progress = 0
	total_kills = 0
	max_chain_count = 0
	elapsed_time = 0.0
	is_game_over = false
	is_intermission = false
	is_victory = false
	pending_friendly_minions = 0
	spawn_epoch += 1
	pending_singularity_burst = false
	active_explosion_chain_id = 0
	_energy_reach_seq = 0
	_energy_last_reach_order[CodeColor.RED] = 0
	_energy_last_reach_order[CodeColor.BLUE] = 0
	_energy_last_reach_order[CodeColor.PURPLE] = 0
	active_port = make_balanced_port("均衡端口 · WAVE 1", "安全")
	installed_patches.clear()
	patch_stacks.clear()
	next_patch_choice_count = 3
	current_form = _forms.get(&"blank", null) as EvolutionFormData
	_emit_energy()
	SignalBus.overload_progress_changed.emit(overload_progress, get_overload_threshold(), 0.0)


func allocate_detonation_chain_id() -> int:
	_detonation_chain_seq += 1
	return _detonation_chain_seq


func get_wave_config(wave_index: int) -> Dictionary:
	var idx: int = clampi(wave_index - 1, 0, WAVE_CONFIGS.size() - 1)
	return WAVE_CONFIGS[idx]


func get_color(color_type: int) -> Color:
	match color_type:
		CodeColor.RED:
			return COLOR_RED
		CodeColor.BLUE:
			return COLOR_BLUE
		CodeColor.PURPLE:
			return COLOR_PURPLE
		_:
			return COLOR_WHITE


func get_hdr_color(color_type: int, boost: float = 1.8) -> Color:
	var base: Color = get_color(color_type)
	return Color(base.r * boost, base.g * boost, base.b * boost, base.a)


func get_energy(color_type: int) -> int:
	return int(energy_counts.get(color_type, 0))


func get_current_threshold() -> int:
	if current_tier == 0:
		return maxi(int(roundf(float(TIER1_THRESHOLD) * get_threshold_mult())), 1)
	elif current_tier == 1:
		return maxi(int(roundf(float(TIER2_THRESHOLD) * get_threshold_mult())), 1)
	return get_overload_threshold()


func get_overload_threshold() -> int:
	return maxi(int(roundf(float(OVERLOAD_SINGULARITY_THRESHOLD) * get_threshold_mult())), 1)


func get_permanent_overload_damage_mult() -> float:
	# M2.5 收敛：移除无限叠加的永久伤害加成（奇点爆发改为 6s 奇点超频状态）
	return 1.0


func is_color_in_active_form(color_type: int) -> bool:
	if current_form == null or current_tier == 0:
		return false
	if current_form.color_type == color_type:
		return true
	if current_form.secondary_color_type != 0 and current_form.secondary_color_type == color_type:
		return true
	return false


func get_patch_count(patch_id: StringName) -> int:
	return int(patch_stacks.get(patch_id, 0))


func get_projected_threshold_with_extra_p04(extra: int = 1) -> int:
	var mult: float = pow(0.8, float(get_patch_count(&"P04") + extra))
	var base: int = TIER1_THRESHOLD if current_tier == 0 else (TIER2_THRESHOLD if current_tier == 1 else OVERLOAD_SINGULARITY_THRESHOLD)
	return maxi(int(roundf(float(base) * mult)), 1)


func get_projected_overload_threshold_with_extra_p04(extra: int = 1) -> int:
	var mult: float = pow(0.8, float(get_patch_count(&"P04") + extra))
	return maxi(int(roundf(float(OVERLOAD_SINGULARITY_THRESHOLD) * mult)), 1)


func resolve_qualified_color_for_threshold(threshold: int) -> int:
	var colors: Array[int] = [CodeColor.RED, CodeColor.BLUE, CodeColor.PURPLE]
	var best_color: int = -1
	var best_val: int = -1
	var best_order: int = 2147483647
	for c in colors:
		var val: int = get_energy(c)
		if val < threshold:
			continue
		var ord_val: int = int(_energy_last_reach_order.get(c, 0))
		if val > best_val or (val == best_val and ord_val < best_order):
			best_val = val
			best_order = ord_val
			best_color = c
	return best_color


func preview_form_for_color(color_type: int) -> EvolutionFormData:
	_load_forms()
	if current_tier == 0:
		var t1_id: StringName = _resolve_tier1_form_id(color_type)
		return _forms.get(t1_id, null) as EvolutionFormData
	elif current_tier == 1:
		var t2_id: StringName = _resolve_tier2_form_id(primary_color, color_type)
		return _forms.get(t2_id, null) as EvolutionFormData
	return current_form


func preview_p04_effect() -> Dictionary:
	var cur_thresh: int = get_current_threshold()
	var new_thresh: int = get_projected_threshold_with_extra_p04(1)
	if current_tier < 2:
		var q_color: int = resolve_qualified_color_for_threshold(new_thresh)
		if q_color != -1:
			var target_form: EvolutionFormData = preview_form_for_color(q_color)
			var f_name: String = target_form.display_name if target_form != null else "新形态"
			return {
				"will_evolve": true,
				"will_burst": false,
				"old_threshold": cur_thresh,
				"new_threshold": new_thresh,
				"target_form": target_form,
				"text": "阈值 %d → %d：立即编译【%s】" % [cur_thresh, new_thresh, f_name],
			}
		return {
			"will_evolve": false,
			"will_burst": false,
			"old_threshold": cur_thresh,
			"new_threshold": new_thresh,
			"target_form": null,
			"text": "本阶进化阈值 %d → %d" % [cur_thresh, new_thresh],
		}
	else:
		var ov_cur: int = get_overload_threshold()
		var ov_new: int = get_projected_overload_threshold_with_extra_p04(1)
		if overload_progress >= ov_new:
			var rem: int = overload_progress % ov_new
			return {
				"will_evolve": false,
				"will_burst": true,
				"old_threshold": ov_cur,
				"new_threshold": ov_new,
				"target_form": null,
				"text": "奇点阈值 %d → %d：下波立即触发超频（余 %d 点）" % [ov_cur, ov_new, rem],
			}
		return {
			"will_evolve": false,
			"will_burst": false,
			"old_threshold": ov_cur,
			"new_threshold": ov_new,
			"target_form": null,
			"text": "奇点阈值 %d → %d，还差 %d 点" % [ov_cur, ov_new, ov_new - overload_progress],
		}


func install_patch(patch: PatchData) -> void:
	if patch == null:
		return
	installed_patches.append(patch)
	patch_stacks[patch.patch_id] = get_patch_count(patch.patch_id) + 1
	SignalBus.patch_acquired.emit(patch)
	if patch.patch_id == &"P04":
		evaluate_pending_evolution()
	_emit_energy()
	SignalBus.overload_progress_changed.emit(overload_progress, get_overload_threshold(), 0.0)


func evaluate_pending_evolution() -> bool:
	var threshold: int = get_current_threshold()
	if current_tier < 2:
		var qual_color: int = resolve_qualified_color_for_threshold(threshold)
		if qual_color != -1:
			if current_tier == 0:
				primary_color = qual_color
			var target_form: EvolutionFormData = preview_form_for_color(qual_color)
			if target_form != null:
				_evolve_to(target_form)
				return true
		return false
	else:
		return _check_singularity_burst()


func flush_pending_combat_triggers() -> void:
	if pending_singularity_burst and not is_intermission and not is_game_over and not is_victory:
		pending_singularity_burst = false
		SignalBus.singularity_overload_triggered.emit(SINGULARITY_OVERCLOCK_DURATION)


func get_explosion_damage_mult() -> float:
	return 1.0 + 0.4 * float(get_patch_count(&"P01"))


func get_explosion_radius_mult() -> float:
	var patch_mult: float = 1.0 + 0.2 * float(get_patch_count(&"P01"))
	var form_bonus: float = current_form.explosion_radius_bonus if current_form != null else 0.0
	return patch_mult * (1.0 + form_bonus)


func get_chain_radius_mult() -> float:
	return 1.0 + 0.35 * float(get_patch_count(&"P02"))


func get_effective_chain_radius() -> float:
	return FRAGMENT_CHAIN_RADIUS * get_chain_radius_mult()


func get_chain_damage_step() -> float:
	return 0.08 * float(get_patch_count(&"P02"))


func get_chain_heal_amount() -> float:
	return 3.0 * float(get_patch_count(&"P03"))


func get_threshold_mult() -> float:
	return pow(0.8, float(get_patch_count(&"P04")))


func get_patch_move_speed_mult() -> float:
	return 1.0 + 0.15 * float(get_patch_count(&"P05"))


func get_patch_attack_speed_mult() -> float:
	return 1.0 + 0.15 * float(get_patch_count(&"P05"))


func get_fragment_lifetime_bonus() -> float:
	return 10.0 * float(get_patch_count(&"P07"))


func has_magnetic_filter() -> bool:
	return get_patch_count(&"P08") > 0


func get_bonus_drop_chance() -> float:
	return minf(0.15 * float(get_patch_count(&"P09")), 0.75)


func get_detonate_cooldown_mult() -> float:
	return pow(0.65, float(get_patch_count(&"P10")))


func roll_patch_choices(count: int) -> Array[PatchData]:
	_build_patch_catalog()
	var unowned: Array[PatchData] = []
	var owned: Array[PatchData] = []
	for p in _patch_catalog:
		if get_patch_count(p.patch_id) == 0:
			unowned.append(p)
		else:
			owned.append(p)
	unowned.shuffle()
	owned.shuffle()
	var pool: Array[PatchData] = []
	pool.append_array(unowned)
	pool.append_array(owned)
	var result: Array[PatchData] = []
	for i in range(mini(count, pool.size())):
		result.append(pool[i])
	return result


func make_balanced_port(p_name: String, danger: String) -> PortNodeData:
	var port: PortNodeData = PortNodeData.new()
	port.port_name = p_name
	port.red_ratio = 0.34
	port.blue_ratio = 0.33
	port.purple_ratio = 0.33
	port.danger_level = danger
	port.spawn_rate_mult = 1.0
	port.affix_id = &"none"
	port.affix_name = "常规协议"
	port.affix_desc = "三色均衡刷新"
	port.extra_elites = 0
	return port


func make_boss_port() -> PortNodeData:
	var port: PortNodeData = PortNodeData.new()
	port.port_name = "核心杀毒网关 · [BOSS]"
	port.red_ratio = 0.34
	port.blue_ratio = 0.33
	port.purple_ratio = 0.33
	port.danger_level = "终局"
	port.spawn_rate_mult = 1.0
	port.affix_id = &"boss_gateway"
	port.affix_name = "核心杀毒网关"
	port.affix_desc = "无倒计时决战 · 三阶段技能循环 · 定期召唤三色护卫提供碎片补给"
	port.extra_elites = 0
	return port


func get_form_description(form_id: StringName) -> String:
	match form_id:
		&"blank":
			return "全自动锁定最近目标，高速预判直线数据包。"
		&"red_t1":
			return "移速+10%，宽幅赤红扇形斩击并释放猩红剑气，劈斩可消弹，每击杀15敌回1HP。"
		&"blue_t1":
			return "移速+20%、攻速+15%，宽判定瞬发青蓝激光，可穿透2名目标。"
		&"purple_t1":
			return "暴击+10%，高速紫弹挂载病毒码，1.5s后或目标死亡引发紫色AOE爆炸。"
		&"red_t2":
			return "血量+40、范围+50%，360°环形重斩（可消弹）+贴身反伤，每击杀15敌回1HP。"
		&"blue_t2":
			return "移速+30%、暴击+25%，无限穿透高频狙击激光，移动留下霓虹残影。"
		&"purple_t2":
			return "爆炸范围+35%，病毒爆炸自动传染并孵化友方紫色追踪自爆虫。"
		&"red_blue_t2":
			return "移速+15%，高速穿透回旋光刃，飞回核心刮起吸血刀阵并可消弹。"
		&"red_purple_t2":
			return "击退+100%、伤害+30%，重锤轰飞敌人碰撞触发连环大爆炸并可消弹。"
		&"blue_purple_t2":
			return "射速+20%，穿透激光每击穿1名敌人即折射分裂3道追踪副射线。"
		_:
			return "纯 2D 赛博病毒核心。"


func get_patches_summary_lines() -> Array[String]:
	_build_patch_catalog()
	var lines: Array[String] = []
	for p in _patch_catalog:
		var cnt: int = get_patch_count(p.patch_id)
		if cnt > 0:
			lines.append("%s %s ×%d" % [String(p.patch_id), p.display_name, cnt])
	return lines


func roll_port_choices(next_wave_index: int, count: int = 3) -> Array[PortNodeData]:
	var presets: Array[Dictionary] = [
		{"name": "赤红防火墙扇区", "r": 0.7, "b": 0.3, "p": 0.0, "danger": "警告", "mult": 1.08},
		{"name": "赤红纯度主干", "r": 1.0, "b": 0.0, "p": 0.0, "danger": "高危", "mult": 1.18},
		{"name": "幽蓝探针矩阵", "r": 0.0, "b": 0.7, "p": 0.3, "danger": "警告", "mult": 1.08},
		{"name": "幽蓝极速信道", "r": 0.0, "b": 1.0, "p": 0.0, "danger": "高危", "mult": 1.16},
		{"name": "剧紫蠕虫巢穴", "r": 0.0, "b": 0.0, "p": 1.0, "danger": "高危", "mult": 1.22},
		{"name": "红紫爆裂回廊", "r": 0.55, "b": 0.0, "p": 0.45, "danger": "警告", "mult": 1.12},
		{"name": "蓝紫棱镜缓存", "r": 0.0, "b": 0.5, "p": 0.5, "danger": "警告", "mult": 1.1},
		{"name": "均衡混合端口", "r": 0.34, "b": 0.33, "p": 0.33, "danger": "安全", "mult": 1.0},
	]
	var affixes: Array[Dictionary] = [
		{"id": &"data_overflow", "name": "数据溢出", "desc": "碎片掉落量 +50%", "elites": 0, "danger_boost": false},
		{"id": &"system_repair", "name": "系统修复", "desc": "进场立即恢复 30% 最大生命", "elites": 0, "danger_boost": false},
		{"id": &"high_bounty", "name": "高危悬赏", "desc": "必刷 2 精英，下波补丁 4 选 1", "elites": 2, "danger_boost": true},
		{"id": &"none", "name": "标准端口", "desc": "稳定数据流量，无附加风险", "elites": 0, "danger_boost": false},
	]
	presets.shuffle()
	affixes.shuffle()

	var result: Array[PortNodeData] = []
	for i in range(mini(count, presets.size())):
		var pr: Dictionary = presets[i]
		var af: Dictionary = affixes[i % affixes.size()]
		var port: PortNodeData = PortNodeData.new()
		port.port_name = "%s · W%d" % [String(pr["name"]), next_wave_index]
		port.red_ratio = float(pr["r"])
		port.blue_ratio = float(pr["b"])
		port.purple_ratio = float(pr["p"])
		port.danger_level = "高危" if bool(af["danger_boost"]) else String(pr["danger"])
		port.spawn_rate_mult = float(pr["mult"]) + (0.1 if bool(af["danger_boost"]) else 0.0)
		port.affix_id = af["id"]
		port.affix_name = String(af["name"])
		port.affix_desc = String(af["desc"])
		port.extra_elites = int(af["elites"])
		result.append(port)
	return result


func _emit_energy() -> void:
	SignalBus.energy_changed.emit(
		get_energy(CodeColor.RED),
		get_energy(CodeColor.BLUE),
		get_energy(CodeColor.PURPLE),
		get_current_threshold()
	)


func _on_fragment_absorbed(color_type: int, value: int) -> void:
	if is_game_over or is_intermission or is_victory:
		return
	if color_type != CodeColor.RED and color_type != CodeColor.BLUE and color_type != CodeColor.PURPLE:
		return

	var threshold: int = get_current_threshold()
	if current_tier == 0 or current_tier == 1:
		var prev_val: int = get_energy(color_type)
		var new_val: int = mini(prev_val + value, threshold)
		if new_val > prev_val:
			energy_counts[color_type] = new_val
			_energy_reach_seq += 1
			_energy_last_reach_order[color_type] = _energy_reach_seq
		if not evaluate_pending_evolution():
			_emit_energy()
	else:
		# M2.5 收敛三色过载协议：满阶吞噬任意色碎片推进 35 点奇点条并触发收敛版收益
		energy_counts[color_type] = get_energy(color_type) + value
		SignalBus.overflow_absorbed.emit(color_type, value)
		overload_progress += value
		_check_singularity_burst()
		SignalBus.overload_progress_changed.emit(overload_progress, get_overload_threshold(), 0.0)
		_emit_energy()


func _check_singularity_burst() -> bool:
	var thresh: int = get_overload_threshold()
	var triggered: bool = false
	while overload_progress >= thresh:
		overload_progress -= thresh
		triggered = true
	if triggered:
		if is_intermission:
			pending_singularity_burst = true
		else:
			SignalBus.singularity_overload_triggered.emit(SINGULARITY_OVERCLOCK_DURATION)
	return triggered


func _resolve_tier1_form_id(color_type: int) -> StringName:
	match color_type:
		CodeColor.RED:
			return &"red_t1"
		CodeColor.BLUE:
			return &"blue_t1"
		CodeColor.PURPLE:
			return &"purple_t1"
		_:
			return &"blank"


func _resolve_tier2_form_id(c1: int, c2: int) -> StringName:
	if c1 == c2:
		match c1:
			CodeColor.RED:
				return &"red_t2"
			CodeColor.BLUE:
				return &"blue_t2"
			CodeColor.PURPLE:
				return &"purple_t2"
	var has_red: bool = (c1 == CodeColor.RED or c2 == CodeColor.RED)
	var has_blue: bool = (c1 == CodeColor.BLUE or c2 == CodeColor.BLUE)
	var has_purple: bool = (c1 == CodeColor.PURPLE or c2 == CodeColor.PURPLE)
	if has_red and has_blue:
		return &"red_blue_t2"
	if has_red and has_purple:
		return &"red_purple_t2"
	if has_blue and has_purple:
		return &"blue_purple_t2"
	return &"red_t2"


func _evolve_to(target_form: EvolutionFormData) -> void:
	if target_form == null:
		return
	current_tier = target_form.tier
	current_form = target_form
	# 一阶/二阶突破时清空三色能量槽，进入下一阶段
	energy_counts[CodeColor.RED] = 0
	energy_counts[CodeColor.BLUE] = 0
	energy_counts[CodeColor.PURPLE] = 0
	_energy_reach_seq = 0
	_energy_last_reach_order[CodeColor.RED] = 0
	_energy_last_reach_order[CodeColor.BLUE] = 0
	_energy_last_reach_order[CodeColor.PURPLE] = 0
	_emit_energy()
	SignalBus.form_evolved.emit(current_form)


func _on_fragment_chain_exploded(chain_count: int, _world_pos: Vector2) -> void:
	if chain_count > max_chain_count:
		max_chain_count = chain_count


func _on_enemy_killed(_enemy: Node2D, _color_type: int, _killer_source: StringName) -> void:
	total_kills += 1


func _on_player_died() -> void:
	is_game_over = true
