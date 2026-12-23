extends CanvasLayer

const Scope := preload("res://scenes/ui/Scope.gd")
const INPUT_GUARD_MS: int = 180

var _next_wave_index: int = 2
var _patch_choices: Array[PatchData] = []
var _port_choices: Array[PortNodeData] = []
var _step_opened_msec: int = 0
var _focus_request_id: int = 0
var _step_consumed: bool = false

@onready var overlay: ColorRect = $Overlay
@onready var title_label: Label = $Overlay/Center/MainVBox/TitleLabel
@onready var subtitle_label: Label = $Overlay/Center/MainVBox/SubtitleLabel
@onready var summary_panel: PanelContainer = $Overlay/Center/MainVBox/SummaryPanel
@onready var summary_label: Label = $Overlay/Center/MainVBox/SummaryPanel/SummaryLabel
@onready var cards_row: HBoxContainer = $Overlay/Center/MainVBox/CardsRow


func _ready() -> void:
	overlay.visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.draw.connect(_draw_scope_frame)
	var sum_sb: StyleBoxFlat = StyleBoxFlat.new()
	sum_sb.bg_color = Scope.GLASS
	sum_sb.border_color = Scope.SCALE
	sum_sb.border_width_left = 1
	sum_sb.border_width_right = 1
	sum_sb.border_width_top = 2
	sum_sb.border_width_bottom = 1
	sum_sb.content_margin_left = 18
	sum_sb.content_margin_right = 18
	sum_sb.content_margin_top = 10
	sum_sb.content_margin_bottom = 10
	summary_panel.add_theme_stylebox_override("panel", sum_sb)


func _draw_scope_frame() -> void:
	var sz: Vector2 = overlay.size
	Scope.brackets(overlay, sz, Vector2(126, 70))
	for edge_y in [42.0, sz.y - 42.0]:
		overlay.draw_line(Vector2(180.0, edge_y), Vector2(sz.x - 180.0, edge_y), Color(Scope.SCALE, 0.7))
		var ticks: int = maxi(int((sz.x - 360.0) / 24.0), 1)
		for i in range(ticks + 1):
			var tx: float = 180.0 + float(i) * 24.0
			var th: float = 7.0 if (i % 5 == 0) else 3.0
			var dir_y: float = 1.0 if edge_y < sz.y * 0.5 else -1.0
			overlay.draw_line(Vector2(tx, edge_y), Vector2(tx, edge_y + dir_y * th), Color(Scope.SCALE, 0.7))


func _exit_tree() -> void:
	_focus_request_id += 1


func _request_focus(btn: Button) -> void:
	_focus_request_id += 1
	var req_id: int = _focus_request_id
	call_deferred(&"_apply_focus_if_current", req_id, btn)


func _apply_focus_if_current(req_id: int, btn: Button) -> void:
	if req_id != _focus_request_id:
		return
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_instance_valid(btn) or not btn.is_inside_tree() or btn.is_queued_for_deletion():
		return
	if not btn.is_visible_in_tree() or btn.disabled or btn.focus_mode == Control.FOCUS_NONE:
		return
	btn.grab_focus()


func open_intermission(cleared_wave: int) -> void:
	_next_wave_index = cleared_wave + 1
	overlay.visible = true
	var patch_count: int = GameState.next_patch_choice_count
	GameState.next_patch_choice_count = 3
	_patch_choices = GameState.roll_patch_choices(patch_count)
	_port_choices = GameState.roll_port_choices(_next_wave_index, 3)
	_show_patch_step(cleared_wave)


func _clear_cards() -> void:
	_focus_request_id += 1
	_step_consumed = false
	for child in cards_row.get_children():
		child.queue_free()


func _disable_all_step_buttons(buttons: Array[Button]) -> void:
	for b in buttons:
		if is_instance_valid(b):
			b.disabled = true


func _route_name(form: EvolutionFormData) -> String:
	return form.display_name if form != null else "?"


func _refresh_summary() -> void:
	var player: Node = get_tree().get_first_node_in_group(&"player")
	var hp_txt: String = "--"
	var shield_txt: String = ""
	if player != null and is_instance_valid(player):
		hp_txt = "%d/%d" % [int(ceilf(float(player.get("hp")))), int(roundf(float(player.get("max_hp"))))]
		var sh: float = float(player.get("overload_shield"))
		if sh > 0.01:
			shield_txt = "  护盾:%d" % int(roundf(sh))
	var form: EvolutionFormData = GameState.current_form
	var form_name: String = "[%d阶] %s" % [form.tier, form.display_name] if form != null else "[0阶] 空白核心"

	if GameState.current_tier >= 2:
		var ov_th: int = GameState.get_overload_threshold()
		var burst_hint: String = "（下波立即触发超频）" if GameState.pending_singularity_burst else ""
		summary_label.text = "HP %s%s  |  %s  |  奇点 %d/%d%s\n满阶收益：红→+2临时盾  ·  蓝→减CD0.25s/加速  ·  紫→追踪飞弹" % [
			hp_txt, shield_txt, form_name, GameState.overload_progress, ov_th, burst_hint
		]
	else:
		var th: int = GameState.get_current_threshold()
		var r_v: int = GameState.get_energy(GameState.CodeColor.RED)
		var b_v: int = GameState.get_energy(GameState.CodeColor.BLUE)
		var p_v: int = GameState.get_energy(GameState.CodeColor.PURPLE)
		var line1: String = "HP %s%s  |  %s  |  红 %d/%d  ·  蓝 %d/%d  ·  紫 %d/%d" % [
			hp_txt, shield_txt, form_name, r_v, th, b_v, th, p_v, th
		]
		var r_f: EvolutionFormData = GameState.preview_form_for_color(GameState.CodeColor.RED)
		var b_f: EvolutionFormData = GameState.preview_form_for_color(GameState.CodeColor.BLUE)
		var p_f: EvolutionFormData = GameState.preview_form_for_color(GameState.CodeColor.PURPLE)
		var label_prefix: String = "二阶去向" if GameState.current_tier == 1 else "一阶去向"
		var line2: String = "%s  红→%s    蓝→%s    紫→%s" % [
			label_prefix,
			_route_name(r_f),
			_route_name(b_f),
			_route_name(p_f),
		]
		summary_label.text = line1 + "\n" + line2


func _p08_tier1_color_labels(color_type: int) -> Dictionary:
	match color_type:
		GameState.CodeColor.RED:
			return {"active": "红色", "other": "蓝、紫"}
		GameState.CodeColor.BLUE:
			return {"active": "蓝色", "other": "红、紫"}
		_:
			return {"active": "紫色", "other": "红、蓝"}


func _build_patch_dynamic_desc(patch: PatchData) -> String:
	var base: String = patch.description
	match patch.patch_id:
		&"P04":
			var pv: Dictionary = GameState.preview_p04_effect()
			return base + "\n▶ 当前：" + String(pv.get("text", ""))
		&"P06":
			var player: Node = get_tree().get_first_node_in_group(&"player")
			if player != null and is_instance_valid(player):
				var cur_max: int = int(roundf(float(player.get("max_hp"))))
				return base + "\n▶ 当前：上限 %d → %d" % [cur_max, cur_max + 25]
		&"P08":
			var owned: bool = GameState.get_patch_count(&"P08") > 0
			if GameState.current_tier >= 2:
				if owned:
					return "已生效（不叠加）：满阶全色碎片拾取半径 +40%（当前 105 px）。"
				return "满阶效果：全色碎片拾取半径 +40%（75 → 105 px）。"
			elif GameState.current_tier == 1:
				var lbls: Dictionary = _p08_tier1_color_labels(GameState.primary_color)
				if owned:
					return "已生效（不叠加）：当前%s 150 px，%s 75 px；满阶后全色 105 px。" % [String(lbls["active"]), String(lbls["other"])]
				return "%s拾取 75 → 150 px，%s仍为 75 px；满阶后全色 105 px。" % [String(lbls["active"]), String(lbls["other"])]
			else:
				if owned:
					return "已生效（不叠加）：空白核心当前全色 75 px；首次进化后同色 150 px，满阶后全色 105 px。"
				return "当前（空白核心）全色仍为 75 px；首次进化后同色变为 150 px，满阶后全色 105 px。"
		&"P10":
			var cur_cd: float = 0.8 * GameState.get_detonate_cooldown_mult()
			var new_cd: float = cur_cd * 0.65
			return base + "\n▶ 当前：引爆冷却 %.2fs → %.2fs" % [cur_cd, new_cd]
	return base


func _make_card_style(accent_col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Scope.GLASS
	sb.border_color = Color(accent_col, 0.85)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 2
	sb.border_width_bottom = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	return sb


func _style_action_button(btn: Button, accent: Color, active_fill: Color = Scope.WHITE) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Scope.GLASS
	normal.border_color = Color(accent, 0.78)
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 1

	var focus_sb: StyleBoxFlat = StyleBoxFlat.new()
	focus_sb.bg_color = active_fill

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_color_override("font_color", Scope.WHITE)
	for state in ["hover", "focus", "pressed", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, focus_sb)
		btn.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
	btn.mouse_entered.connect(btn.grab_focus)


func _wire_horizontal_focus(buttons: Array[Button]) -> void:
	if buttons.is_empty():
		return
	for i in range(buttons.size()):
		var b: Button = buttons[i]
		if not is_instance_valid(b) or not b.is_inside_tree():
			continue
		b.focus_mode = Control.FOCUS_ALL
		if buttons.size() > 1:
			var left_btn: Button = buttons[(i - 1 + buttons.size()) % buttons.size()]
			var right_btn: Button = buttons[(i + 1) % buttons.size()]
			if is_instance_valid(left_btn) and left_btn.is_inside_tree():
				b.focus_neighbor_left = b.get_path_to(left_btn)
			if is_instance_valid(right_btn) and right_btn.is_inside_tree():
				b.focus_neighbor_right = b.get_path_to(right_btn)
	_request_focus(buttons[0])


func _is_input_locked() -> bool:
	return (Time.get_ticks_msec() - _step_opened_msec) < INPUT_GUARD_MS


func _show_patch_step(cleared_wave: int) -> void:
	_clear_cards()
	_step_opened_msec = Time.get_ticks_msec()
	_refresh_summary()
	title_label.text = "WAVE %d 已清除  ·  编译底层固件补丁" % cleared_wave
	title_label.add_theme_color_override("font_color", Scope.WHITE)
	subtitle_label.text = "步骤 1 / 2  ·  从 %d 枚补丁中选择 1 枚装入（方向键切换 / Enter 确认）" % _patch_choices.size()

	var is_four: bool = _patch_choices.size() >= 4
	var card_w: float = 228.0 if is_four else 260.0
	var buttons: Array[Button] = []

	for patch in _patch_choices:
		var accent := Scope.trace_color(patch.accent_color)
		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = Vector2(card_w, 255)
		card.add_theme_stylebox_override("panel", _make_card_style(accent))

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		card.add_child(vbox)

		var id_lbl: Label = Label.new()
		id_lbl.text = "%s  ·  %s" % [String(patch.patch_id), patch.tag]
		id_lbl.add_theme_font_size_override("font_size", 13)
		id_lbl.add_theme_color_override("font_color", accent)
		vbox.add_child(id_lbl)

		var name_lbl: Label = Label.new()
		name_lbl.text = patch.display_name
		name_lbl.add_theme_font_size_override("font_size", 19)
		name_lbl.add_theme_color_override("font_color", Scope.WHITE)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(name_lbl)

		var stack_cnt: int = GameState.get_patch_count(patch.patch_id)
		if stack_cnt > 0:
			var st_lbl: Label = Label.new()
			if patch.patch_id == &"P08":
				st_lbl.text = "已安装 ×%d（已生效，不叠加半径）" % stack_cnt
			else:
				st_lbl.text = "已安装 ×%d（可叠加）" % stack_cnt
			st_lbl.add_theme_font_size_override("font_size", 12)
			st_lbl.add_theme_color_override("font_color", Scope.AMBER)
			vbox.add_child(st_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.text = _build_patch_dynamic_desc(patch)
		desc_lbl.add_theme_font_size_override("font_size", 13)
		desc_lbl.add_theme_color_override("font_color", Color(Scope.WHITE, 0.78))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(desc_lbl)

		var btn: Button = Button.new()
		btn.text = "编译安装"
		btn.custom_minimum_size = Vector2(0, 38)
		_style_action_button(btn, accent)
		btn.pressed.connect(func() -> void:
			if _is_input_locked() or _step_consumed:
				return
			_step_consumed = true
			_disable_all_step_buttons(buttons)
			GameState.install_patch(patch)
			AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
			_show_port_step()
		)
		vbox.add_child(btn)
		buttons.append(btn)

		cards_row.add_child(card)

	_wire_horizontal_focus(buttons)


func _show_port_step() -> void:
	AudioManager.music.choose_port()
	_clear_cards()
	_step_opened_msec = Time.get_ticks_msec()
	_refresh_summary()
	if _next_wave_index >= GameState.MAX_WAVES:
		_show_boss_port_step()
		return

	title_label.text = "选择下一波生态端口  ·  WAVE %d" % _next_wave_index
	title_label.add_theme_color_override("font_color", Scope.CYAN)
	subtitle_label.text = "步骤 2 / 2  ·  决定下一波通道配比与风险词条（方向键切换 / Enter 确认）"

	var buttons: Array[Button] = []
	for port in _port_choices:
		var danger_col: Color = Scope.CYAN
		if port.danger_level == "警告":
			danger_col = Scope.AMBER
		elif port.danger_level == "高危":
			danger_col = Scope.RED

		var card: PanelContainer = PanelContainer.new()
		card.custom_minimum_size = Vector2(276, 275)
		card.add_theme_stylebox_override("panel", _make_card_style(danger_col))

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		card.add_child(vbox)

		var danger_lbl: Label = Label.new()
		danger_lbl.text = "[ %s ]" % port.danger_level
		danger_lbl.add_theme_font_size_override("font_size", 14)
		danger_lbl.add_theme_color_override("font_color", danger_col)
		vbox.add_child(danger_lbl)

		var name_lbl: Label = Label.new()
		name_lbl.text = port.port_name
		name_lbl.add_theme_font_size_override("font_size", 18)
		name_lbl.add_theme_color_override("font_color", Scope.WHITE)
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(name_lbl)

		var ratio_lbl: Label = Label.new()
		ratio_lbl.text = "CH-1 %d%%   /   CH-2 %d%%   /   CH-3 %d%%" % [
			int(roundf(port.red_ratio * 100.0)),
			int(roundf(port.blue_ratio * 100.0)),
			int(roundf(port.purple_ratio * 100.0)),
		]
		ratio_lbl.add_theme_font_size_override("font_size", 12)
		ratio_lbl.add_theme_color_override("font_color", Color(Scope.WHITE, 0.78))
		vbox.add_child(ratio_lbl)

		var ratio_bar: HBoxContainer = HBoxContainer.new()
		ratio_bar.custom_minimum_size = Vector2(0, 12)
		ratio_bar.add_theme_constant_override("separation", 2)
		if port.red_ratio > 0.01:
			var r_rect: ColorRect = ColorRect.new()
			r_rect.color = Scope.RED
			r_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_rect.size_flags_stretch_ratio = port.red_ratio
			ratio_bar.add_child(r_rect)
		if port.blue_ratio > 0.01:
			var b_rect: ColorRect = ColorRect.new()
			b_rect.color = Scope.CYAN
			b_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_rect.size_flags_stretch_ratio = port.blue_ratio
			ratio_bar.add_child(b_rect)
		if port.purple_ratio > 0.01:
			var p_rect: ColorRect = ColorRect.new()
			p_rect.color = Scope.VIOLET
			p_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p_rect.size_flags_stretch_ratio = port.purple_ratio
			ratio_bar.add_child(p_rect)
		vbox.add_child(ratio_bar)

		var affix_title: Label = Label.new()
		affix_title.text = "词条  ·  %s" % port.affix_name
		affix_title.add_theme_font_size_override("font_size", 14)
		affix_title.add_theme_color_override("font_color", Scope.AMBER)
		vbox.add_child(affix_title)

		var affix_desc: Label = Label.new()
		affix_desc.text = port.affix_desc
		affix_desc.add_theme_font_size_override("font_size", 13)
		affix_desc.add_theme_color_override("font_color", Color(Scope.WHITE, 0.74))
		affix_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		affix_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(affix_desc)

		var btn: Button = Button.new()
		btn.text = "接入端口  ·  WAVE %d" % _next_wave_index
		btn.custom_minimum_size = Vector2(0, 40)
		_style_action_button(btn, danger_col)
		btn.pressed.connect(func() -> void:
			if _is_input_locked() or _step_consumed:
				return
			_step_consumed = true
			_disable_all_step_buttons(buttons)
			_finish_intermission(port)
		)
		vbox.add_child(btn)
		buttons.append(btn)

		cards_row.add_child(card)

	_wire_horizontal_focus(buttons)


func _show_boss_port_step() -> void:
	var boss_port: PortNodeData = GameState.make_boss_port()
	title_label.text = "终局入侵节点  ·  核心杀毒网关 [BOSS]"
	title_label.add_theme_color_override("font_color", Scope.RED)
	subtitle_label.text = "步骤 2 / 2  ·  警告：检测到终局防护协议，无波次倒计时"

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 260)
	card.add_theme_stylebox_override("panel", _make_card_style(Scope.AMBER))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = "[ 终局警示  ·  WAVE 6 / 6 ]"
	tag_lbl.add_theme_font_size_override("font_size", 14)
	tag_lbl.add_theme_color_override("font_color", Scope.RED)
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(tag_lbl)

	var name_lbl: Label = Label.new()
	name_lbl.text = "核心杀毒网关"
	name_lbl.add_theme_font_size_override("font_size", 26)
	name_lbl.add_theme_color_override("font_color", Scope.AMBER)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(name_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "三阶段循环：白金弹幕（可劈斩消弹） · 交叉激光（强制走位） · 防火墙收缩。\nBoss 受击剥落碎片并定期召唤三色护卫，拾取可触发过载超频或就地爆破。"
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.add_theme_color_override("font_color", Color(Scope.WHITE, 0.85))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(desc_lbl)

	var btn: Button = Button.new()
	btn.text = "突破网关  ·  开始最终决战"
	btn.custom_minimum_size = Vector2(0, 44)
	_style_action_button(btn, Scope.AMBER, Scope.AMBER)
	var btns: Array[Button] = [btn]
	btn.pressed.connect(func() -> void:
		if _is_input_locked() or _step_consumed:
			return
		_step_consumed = true
		_disable_all_step_buttons(btns)
		_finish_intermission(boss_port)
	)
	vbox.add_child(btn)

	cards_row.add_child(card)
	_wire_horizontal_focus(btns)


func _finish_intermission(port: PortNodeData) -> void:
	_focus_request_id += 1
	overlay.visible = false
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != null and is_instance_valid(player) and player.has_method(&"lock_detonate_input"):
		player.call(&"lock_detonate_input", 0.2)
	AudioManager.play_sfx(&"boss_phase" if _next_wave_index >= GameState.MAX_WAVES else &"ui_click", 1.0, -10.0)
	SignalBus.intermission_completed.emit(port)
