extends CanvasLayer

const Scope := preload("res://scenes/ui/Scope.gd")

const BOSS_DOCK_BOTTOM: int = 0
const BOSS_DOCK_TOP: int = 1

var _no_target_timer: float = 0.0
var _stats_refresh_timer: float = 0.0
var _banner_active: bool = false
var _banner_start_usec: int = 0
var _wave_index: int = 1
var _wave_rem_time: float = 35.0
var _wave_max_enemies: int = 25
var _overclock_rem_time: float = 0.0
var _tutorial_timer: float = 12.0
var _tutorial_fading: bool = false
var _tutorial_hidden_by_occlusion: bool = false
var _max_tier_hint_shown: bool = false
var _pending_max_tier_hint: bool = false
var _singularity_banner_shown: bool = false
var _boss_name: String = "核心杀毒网关"
var _boss_phase: int = 1
var _boss_dock: int = BOSS_DOCK_BOTTOM
var _boss_dock_cooldown: float = 0.0
var _focus_request_id: int = 0
var _overlay_anim_t: float = 0.0

@onready var coordinates: Label = $Root/Coordinates
var _last_position := Vector2i.ZERO
var _last_shield: float = 0.0
var _last_max_shield: float = 20.0
var _last_aegis: bool = false
var _last_det_rem: float = 0.0
var _last_det_dur: float = 0.8
var _last_ov_prog: int = 0
var _last_ov_thresh: int = 35
var _last_tutorial_is_t2: bool = false
var _last_banner_kind: StringName = &""
var _last_banner_form: EvolutionFormData = null

@onready var hp_bar: ProgressBar = $Root/TopPanel/TopMargin/TopVBox/StatusRow/HPBox/HPBar
@onready var hp_value: Label = $Root/TopPanel/TopMargin/TopVBox/StatusRow/HPBox/HPValue
@onready var shield_label: Label = $Root/TopPanel/TopMargin/TopVBox/StatusRow/HPBox/ShieldLabel
@onready var form_label: Label = $Root/TopPanel/TopMargin/TopVBox/StatusRow/FormLabel
@onready var stats_label: Label = $Root/TopPanel/TopMargin/TopVBox/StatusRow/StatsLabel

@onready var energy_row: HBoxContainer = $Root/TopPanel/TopMargin/TopVBox/EnergyRow
@onready var red_bar: ProgressBar = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/RedBox/RedBar
@onready var red_value: Label = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/RedBox/RedValue
@onready var blue_bar: ProgressBar = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/BlueBox/BlueBar
@onready var blue_value: Label = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/BlueBox/BlueValue
@onready var purple_bar: ProgressBar = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/PurpleBox/PurpleBar
@onready var purple_value: Label = $Root/TopPanel/TopMargin/TopVBox/EnergyRow/PurpleBox/PurpleValue

@onready var overload_row: HBoxContainer = $Root/TopPanel/TopMargin/TopVBox/OverloadRow
@onready var overload_title: Label = $Root/TopPanel/TopMargin/TopVBox/OverloadRow/OverloadTitle
@onready var overload_bar: ProgressBar = $Root/TopPanel/TopMargin/TopVBox/OverloadRow/OverloadBar
@onready var overload_value: Label = $Root/TopPanel/TopMargin/TopVBox/OverloadRow/OverloadValue
@onready var overload_stack_label: Label = $Root/TopPanel/TopMargin/TopVBox/OverloadRow/OverloadStackLabel
@onready var help_label: Label = $Root/HelpLabel

@onready var boss_panel: PanelContainer = $Root/BossPanel
@onready var boss_name_label: Label = $Root/BossPanel/BossMargin/BossVBox/BossTopRow/BossNameLabel
@onready var boss_hp_value: Label = $Root/BossPanel/BossMargin/BossVBox/BossTopRow/BossHPValue
@onready var boss_hp_bar: ProgressBar = $Root/BossPanel/BossMargin/BossVBox/BossHPBar

@onready var compile_banner: PanelContainer = $Root/CompileBanner
@onready var compile_label: Label = $Root/CompileBanner/CompileLabel

@onready var tutorial_panel: PanelContainer = $Root/TutorialPanel
@onready var tutorial_label: Label = $Root/TutorialPanel/TutorialLabel

@onready var detonate_panel: PanelContainer = $Root/DetonatePanel
@onready var detonate_status: Label = $Root/DetonatePanel/DetonateMargin/DetonateVBox/DetonateStatus
@onready var detonate_bar: ProgressBar = $Root/DetonatePanel/DetonateMargin/DetonateVBox/DetonateBar

@onready var patches_label: Label = $Root/PatchesLabel
@onready var game_over_overlay: ColorRect = $Root/GameOverOverlay
@onready var game_over_vbox: VBoxContainer = $Root/GameOverOverlay/CenterBox/GameOverVBox
@onready var defeat_wave: Control = $Root/GameOverOverlay/CenterBox/GameOverVBox/DefeatWave
@onready var game_over_title: Label = $Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverTitle
@onready var game_over_stats: Label = $Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverStats
@onready var game_over_patches: Label = $Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverPatches
@onready var go_retry_btn: Button = $Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverButtons/RetryBtn
@onready var go_menu_btn: Button = $Root/GameOverOverlay/CenterBox/GameOverVBox/GameOverButtons/MenuBtn
@onready var victory_overlay: ColorRect = $Root/VictoryOverlay
@onready var victory_vbox: VBoxContainer = $Root/VictoryOverlay/CenterBox/VictoryVBox
@onready var victory_wave: Control = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryWave
@onready var victory_title: Label = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryTitle
@onready var victory_stats: Label = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryStats
@onready var victory_patches: Label = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryPatches
@onready var vic_retry_btn: Button = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryButtons/RetryBtn
@onready var vic_menu_btn: Button = $Root/VictoryOverlay/CenterBox/VictoryVBox/VictoryButtons/MenuBtn


func _ready() -> void:
	_setup_styles()
	compile_banner.modulate.a = 0.0
	compile_banner.visible = false
	boss_panel.visible = false
	game_over_overlay.visible = false
	victory_overlay.visible = false
	tutorial_panel.visible = true
	tutorial_panel.modulate.a = 1.0
	_tutorial_timer = 12.0
	_tutorial_fading = false
	_tutorial_hidden_by_occlusion = false
	_max_tier_hint_shown = false
	_pending_max_tier_hint = false
	_singularity_banner_shown = false
	_set_boss_panel_dock(BOSS_DOCK_BOTTOM)
	_boss_dock_cooldown = 0.0
	shield_label.text = ""
	_last_tutorial_is_t2 = false
	_refresh_patches_corner()

	go_retry_btn.pressed.connect(_on_retry_pressed)
	go_menu_btn.pressed.connect(_on_menu_pressed)
	vic_retry_btn.pressed.connect(_on_retry_pressed)
	vic_menu_btn.pressed.connect(_on_menu_pressed)

	SettingsManager.language_changed.connect(_on_language_changed)
	SignalBus.player_hp_changed.connect(_on_player_hp_changed)
	SignalBus.player_shield_changed.connect(_on_player_shield_changed)
	SignalBus.energy_changed.connect(_on_energy_changed)
	SignalBus.overload_progress_changed.connect(_on_overload_progress_changed)
	SignalBus.singularity_overload_triggered.connect(_on_singularity_overload_triggered)
	SignalBus.form_evolved.connect(_on_form_evolved)
	SignalBus.fragment_chain_exploded.connect(_on_fragment_chain_exploded)
	SignalBus.detonate_cooldown_changed.connect(_on_detonate_cooldown_changed)
	SignalBus.detonate_failed_no_target.connect(_on_detonate_failed_no_target)
	SignalBus.player_died.connect(_on_player_died)
	SignalBus.wave_started.connect(_on_wave_started)
	SignalBus.wave_time_updated.connect(_on_wave_time_updated)
	SignalBus.patch_acquired.connect(_on_patch_acquired)
	SignalBus.boss_spawned.connect(_on_boss_spawned)
	SignalBus.boss_hp_changed.connect(_on_boss_hp_changed)
	SignalBus.boss_phase_changed.connect(_on_boss_phase_changed)
	SignalBus.boss_defeated.connect(_on_boss_defeated)
	SignalBus.intermission_started.connect(_on_intermission_started)
	SignalBus.game_victory.connect(_on_game_victory)
	SignalBus.m2_victory.connect(_on_game_victory)

	var player := get_tree().get_first_node_in_group(&"player")
	if player != null:
		_on_player_hp_changed(player.hp, player.max_hp)
	_sync_energy_or_overload_visibility()
	if GameState.current_form != null:
		_update_form_label(GameState.current_form)
	_on_energy_changed(
		GameState.get_energy(GameState.CodeColor.RED),
		GameState.get_energy(GameState.CodeColor.BLUE),
		GameState.get_energy(GameState.CodeColor.PURPLE),
		GameState.get_current_threshold()
	)
	_on_overload_progress_changed(
		GameState.overload_progress,
		GameState.get_overload_threshold(),
		0.0
	)
	_on_detonate_cooldown_changed(0.0, 0.8)
	_refresh_locale()


func _exit_tree() -> void:
	_focus_request_id += 1
	if SettingsManager.language_changed.is_connected(_on_language_changed):
		SettingsManager.language_changed.disconnect(_on_language_changed)
	if SignalBus.player_hp_changed.is_connected(_on_player_hp_changed):
		SignalBus.player_hp_changed.disconnect(_on_player_hp_changed)
	if SignalBus.player_shield_changed.is_connected(_on_player_shield_changed):
		SignalBus.player_shield_changed.disconnect(_on_player_shield_changed)
	if SignalBus.energy_changed.is_connected(_on_energy_changed):
		SignalBus.energy_changed.disconnect(_on_energy_changed)
	if SignalBus.overload_progress_changed.is_connected(_on_overload_progress_changed):
		SignalBus.overload_progress_changed.disconnect(_on_overload_progress_changed)
	if SignalBus.singularity_overload_triggered.is_connected(_on_singularity_overload_triggered):
		SignalBus.singularity_overload_triggered.disconnect(_on_singularity_overload_triggered)
	if SignalBus.form_evolved.is_connected(_on_form_evolved):
		SignalBus.form_evolved.disconnect(_on_form_evolved)
	if SignalBus.fragment_chain_exploded.is_connected(_on_fragment_chain_exploded):
		SignalBus.fragment_chain_exploded.disconnect(_on_fragment_chain_exploded)
	if SignalBus.detonate_cooldown_changed.is_connected(_on_detonate_cooldown_changed):
		SignalBus.detonate_cooldown_changed.disconnect(_on_detonate_cooldown_changed)
	if SignalBus.detonate_failed_no_target.is_connected(_on_detonate_failed_no_target):
		SignalBus.detonate_failed_no_target.disconnect(_on_detonate_failed_no_target)
	if SignalBus.player_died.is_connected(_on_player_died):
		SignalBus.player_died.disconnect(_on_player_died)
	if SignalBus.wave_started.is_connected(_on_wave_started):
		SignalBus.wave_started.disconnect(_on_wave_started)
	if SignalBus.wave_time_updated.is_connected(_on_wave_time_updated):
		SignalBus.wave_time_updated.disconnect(_on_wave_time_updated)
	if SignalBus.patch_acquired.is_connected(_on_patch_acquired):
		SignalBus.patch_acquired.disconnect(_on_patch_acquired)
	if SignalBus.boss_spawned.is_connected(_on_boss_spawned):
		SignalBus.boss_spawned.disconnect(_on_boss_spawned)
	if SignalBus.boss_hp_changed.is_connected(_on_boss_hp_changed):
		SignalBus.boss_hp_changed.disconnect(_on_boss_hp_changed)
	if SignalBus.boss_phase_changed.is_connected(_on_boss_phase_changed):
		SignalBus.boss_phase_changed.disconnect(_on_boss_phase_changed)
	if SignalBus.boss_defeated.is_connected(_on_boss_defeated):
		SignalBus.boss_defeated.disconnect(_on_boss_defeated)
	if SignalBus.intermission_started.is_connected(_on_intermission_started):
		SignalBus.intermission_started.disconnect(_on_intermission_started)
	if SignalBus.game_victory.is_connected(_on_game_victory):
		SignalBus.game_victory.disconnect(_on_game_victory)
	if SignalBus.m2_victory.is_connected(_on_game_victory):
		SignalBus.m2_victory.disconnect(_on_game_victory)


func _on_language_changed(_locale: String) -> void:
	_refresh_locale()


func _refresh_locale() -> void:
	var is_en: bool = Locale.is_en()
	overload_title.text = Locale.t(&"hud_overload_title")
	help_label.text = Locale.t(&"hud_help")
	tutorial_label.text = Locale.t(&"hud_tutorial_t2" if _last_tutorial_is_t2 else &"hud_tutorial_w1")
	tutorial_label.add_theme_font_size_override("font_size", 14 if is_en else 15)
	detonate_status.add_theme_font_size_override("font_size", 14 if is_en else 16)
	help_label.add_theme_font_size_override("font_size", 14 if is_en else 15)
	overload_stack_label.add_theme_font_size_override("font_size", 14 if is_en else 15)

	game_over_title.text = Locale.t(&"result_gameover_title")
	victory_title.text = Locale.t(&"result_victory_title")
	go_retry_btn.text = Locale.t(&"result_retry")
	go_menu_btn.text = Locale.t(&"result_menu")
	vic_retry_btn.text = Locale.t(&"result_retry")
	vic_menu_btn.text = Locale.t(&"result_menu")

	if GameState.current_form != null:
		_update_form_label(GameState.current_form)
	_on_player_shield_changed(_last_shield, _last_max_shield, _last_aegis)
	_on_overload_progress_changed(_last_ov_prog, _last_ov_thresh, _overclock_rem_time)
	_refresh_detonate_label()
	_refresh_patches_corner()
	_refresh_stats_label()
	if boss_panel.visible:
		boss_name_label.text = "%s [%s]" % [Locale.boss_name(_boss_name), Locale.boss_phase(_boss_phase)]
	if _banner_active:
		if _last_banner_kind == &"compile" and _last_banner_form != null:
			compile_label.text = Locale.tf(&"hud_banner_compile_fmt", [Locale.form_name(_last_banner_form)])
		elif _last_banner_kind == &"singularity":
			compile_label.text = Locale.t(&"hud_banner_singularity")
	if game_over_overlay.visible:
		game_over_stats.text = _build_result_text()
		game_over_patches.text = _build_patches_text()
	if victory_overlay.visible:
		victory_stats.text = _build_result_text()
		victory_patches.text = _build_patches_text()


func _refresh_detonate_label() -> void:
	if _no_target_timer > 0.0:
		detonate_status.text = Locale.t(&"hud_detonate_empty")
		detonate_status.add_theme_color_override("font_color", Scope.AMBER)
	elif _last_det_rem <= 0.001:
		detonate_status.text = Locale.t(&"hud_detonate_ready")
		detonate_status.add_theme_color_override("font_color", Scope.CYAN)
		_style_bar(detonate_bar, Scope.CYAN)
	else:
		detonate_status.text = Locale.tf(&"hud_detonate_cd_fmt", [_last_det_rem])
		detonate_status.add_theme_color_override("font_color", Scope.WHITE)
		_style_bar(detonate_bar, Color(Scope.CYAN, 0.7))


func _refresh_patches_corner() -> void:
	var tags: Array[String] = []
	for key in GameState.patch_stacks.keys():
		var cnt: int = int(GameState.patch_stacks[key])
		tags.append("[%s]" % String(key) if cnt == 1 else "[%s×%d]" % [String(key), cnt])
	patches_label.text = Locale.tf(&"hud_patches_fmt", [" ".join(tags) if not tags.is_empty() else Locale.t(&"hud_none")])


func _refresh_stats_label() -> void:
	var enemy_count: int = get_tree().get_nodes_in_group(&"enemies").size()
	if _wave_index >= GameState.MAX_WAVES:
		stats_label.text = Locale.tf(&"hud_stats_boss_fmt", [_wave_index, GameState.MAX_WAVES, enemy_count, GameState.total_kills])
	else:
		var secs: int = maxi(int(ceilf(_wave_rem_time)), 0)
		var mm: int = secs / 60
		var ss: int = secs % 60
		stats_label.text = Locale.tf(&"hud_stats_wave_fmt", [_wave_index, GameState.MAX_WAVES, mm, ss, enemy_count, _wave_max_enemies, GameState.total_kills])


func _process(delta: float) -> void:
	if _no_target_timer > 0.0:
		_no_target_timer -= delta
		if _no_target_timer <= 0.0:
			_refresh_detonate_label()

	var player_node: Node = get_tree().get_first_node_in_group(&"player")
	if player_node is Node2D:
		var pos := Vector2i(player_node.global_position.round())
		if pos != _last_position:
			_last_position = pos
			coordinates.text = "X  %+05d     Y  %+05d" % [pos.x, pos.y]
	var oc_rem: float = 0.0
	if player_node != null and is_instance_valid(player_node) and player_node.has_method(&"get_singularity_overclock_remaining"):
		oc_rem = float(player_node.call(&"get_singularity_overclock_remaining"))
	_overclock_rem_time = oc_rem
	if oc_rem > 0.0:
		overload_stack_label.text = Locale.tf(&"hud_overload_active_fmt", [oc_rem])
		overload_stack_label.add_theme_color_override("font_color", Scope.AMBER)
	elif GameState.current_tier >= 2:
		overload_stack_label.text = Locale.tf(&"hud_overload_ready_fmt", [GameState.get_overload_threshold()])
		overload_stack_label.add_theme_color_override("font_color", Scope.WHITE)

	if (tutorial_panel.visible or _tutorial_hidden_by_occlusion) and not GameState.is_intermission and not GameState.is_game_over and not GameState.is_victory:
		var occluded: bool = (not _tutorial_fading) and _is_tutorial_occluding_combat()
		if occluded:
			tutorial_panel.visible = false
			_tutorial_hidden_by_occlusion = true
		else:
			if _tutorial_hidden_by_occlusion and _tutorial_timer > 0.0:
				tutorial_panel.visible = true
				_tutorial_hidden_by_occlusion = false
			if tutorial_panel.visible:
				if not _tutorial_fading:
					if _wave_index > 1 and not _max_tier_hint_shown:
						_tutorial_fading = true
					else:
						_tutorial_timer -= delta
						if _tutorial_timer <= 0.0:
							_tutorial_fading = true
				if _tutorial_fading:
					tutorial_panel.modulate.a = maxf(tutorial_panel.modulate.a - delta * 1.4, 0.0)
					if tutorial_panel.modulate.a <= 0.01:
						tutorial_panel.visible = false
						_tutorial_hidden_by_occlusion = false

	_stats_refresh_timer -= delta
	if _stats_refresh_timer <= 0.0:
		_stats_refresh_timer = 0.12
		_refresh_stats_label()

	if GameState.is_intermission and _banner_active:
		_dismiss_banner()

	if _boss_dock_cooldown > 0.0:
		_boss_dock_cooldown = maxf(_boss_dock_cooldown - delta, 0.0)
	if boss_panel.visible:
		_update_boss_panel_dodge()

	if game_over_overlay.visible or victory_overlay.visible:
		_overlay_anim_t += delta
		if victory_overlay.visible:
			victory_wave.queue_redraw()
			victory_overlay.queue_redraw()
		if game_over_overlay.visible:
			defeat_wave.queue_redraw()
			game_over_overlay.queue_redraw()

	if _banner_active:
		var elapsed: float = float(Time.get_ticks_usec() - _banner_start_usec) / 1_000_000.0
		if elapsed < 0.16:
			var t_in: float = clampf(elapsed / 0.16, 0.0, 1.0)
			compile_banner.modulate.a = t_in
		elif elapsed < 2.06:
			compile_banner.modulate.a = 1.0
			compile_banner.scale = Vector2.ONE
		elif elapsed < 2.46:
			var t_out: float = clampf((elapsed - 2.06) / 0.4, 0.0, 1.0)
			compile_banner.modulate.a = 1.0 - t_out
		else:
			compile_banner.modulate.a = 0.0
			compile_banner.visible = false
			_banner_active = false


func _setup_styles() -> void:
	var empty := StyleBoxEmpty.new()
	for panel: PanelContainer in [detonate_panel, boss_panel, tutorial_panel, compile_banner]:
		panel.add_theme_stylebox_override("panel", empty)
	for branch: Control in [$Root/TopPanel, coordinates, boss_panel, detonate_panel, tutorial_panel, compile_banner, patches_label, $Root/HelpLabel]:
		var labels := branch.find_children("*", "Label")
		if branch is Label:
			labels.append(branch)
		for label: Label in labels:
			label.add_theme_color_override("font_color", Color(Scope.WHITE, 0.88))
			label.add_theme_color_override("font_outline_color", Scope.GLASS)
			label.add_theme_constant_override("outline_size", 4)
	for bar: ProgressBar in [hp_bar, red_bar, blue_bar, purple_bar, overload_bar, boss_hp_bar, detonate_bar]:
		bar.add_theme_stylebox_override("background", empty)
		bar.add_theme_stylebox_override("fill", empty)
		bar.draw.connect(_draw_led.bind(bar))
	_style_bar(hp_bar, Scope.WHITE)
	_style_bar(overload_bar, Scope.AMBER)
	_style_bar(boss_hp_bar, Scope.AMBER)
	_style_bar(detonate_bar, Scope.CYAN)
	for bar: ProgressBar in [red_bar, blue_bar, purple_bar]:
		var ink := Scope.channel(bar.get_parent().get_index() + 1)
		_style_bar(bar, ink)
		for label: Label in bar.get_parent().find_children("*", "Label"):
			label.add_theme_color_override("font_color", ink)
	overload_value.add_theme_color_override("font_color", Scope.AMBER)
	shield_label.add_theme_color_override("font_color", Scope.CYAN)
	boss_name_label.add_theme_color_override("font_color", Scope.AMBER)

	# Result overlays: unify buttons & oscilloscope frame / waveforms.
	game_over_overlay.draw.connect(_draw_result_frame.bind(game_over_overlay, game_over_vbox, Scope.RED))
	victory_overlay.draw.connect(_draw_result_frame.bind(victory_overlay, victory_vbox, Scope.AMBER))
	defeat_wave.draw.connect(_draw_defeat_wave)
	victory_wave.draw.connect(_draw_victory_wave)
	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Scope.GLASS
	btn_normal.border_color = Scope.SCALE
	btn_normal.set_border_width_all(1)
	var btn_active := StyleBoxFlat.new()
	btn_active.bg_color = Scope.WHITE
	for btn: Button in [go_retry_btn, go_menu_btn, vic_retry_btn, vic_menu_btn]:
		btn.focus_mode = Control.FOCUS_ALL
		btn.add_theme_stylebox_override("normal", btn_normal)
		btn.add_theme_color_override("font_color", Scope.WHITE)
		for state in ["hover", "pressed", "focus", "hover_pressed"]:
			btn.add_theme_stylebox_override(state, btn_active)
			btn.add_theme_color_override("font_" + state + "_color", Scope.GLASS)
		btn.mouse_entered.connect(btn.grab_focus)


func _draw_result_frame(overlay_ctrl: ColorRect, box: VBoxContainer, accent: Color) -> void:
	Scope.brackets(overlay_ctrl, overlay_ctrl.size, Vector2(126, 70))
	var card_rect := box.get_global_rect().grow_individual(34.0, 26.0, 34.0, 28.0)
	card_rect.position -= overlay_ctrl.global_position
	overlay_ctrl.draw_rect(card_rect, Scope.GLASS, true)
	overlay_ctrl.draw_rect(card_rect, Scope.SCALE, false, 1.0)
	overlay_ctrl.draw_line(card_rect.position, Vector2(card_rect.end.x, card_rect.position.y), accent, 2.5)


func _draw_wave_box(c: Control) -> Rect2:
	var r := Rect2(Vector2.ZERO, c.size)
	c.draw_rect(r, Color(0.018, 0.036, 0.032, 1.0), true)
	c.draw_rect(r, Scope.SCALE, false, 1.0)
	var mid_y: float = r.size.y * 0.5
	c.draw_line(Vector2(0.0, mid_y), Vector2(r.size.x, mid_y), Color(Scope.SCALE, 0.55), 1.0)
	var steps: int = 12
	for i in range(1, steps):
		var tx: float = r.size.x * float(i) / float(steps)
		c.draw_line(Vector2(tx, 0.0), Vector2(tx, r.size.y), Color(Scope.GRID, 0.65), 1.0)
		c.draw_line(Vector2(tx, mid_y - 4.0), Vector2(tx, mid_y + 4.0), Color(Scope.SCALE, 0.7), 1.0)
	return r


func _draw_victory_wave() -> void:
	var r := _draw_wave_box(victory_wave)
	var mid_y: float = r.size.y * 0.5
	var samples: int = 120
	var primary := PackedVector2Array()
	var secondary := PackedVector2Array()
	for i in range(samples + 1):
		var u: float = float(i) / float(samples)
		var x: float = u * r.size.x
		var env: float = sin(u * PI) * 0.85 + 0.15
		var ph: float = u * TAU * 4.0 - _overlay_anim_t * 3.2
		primary.append(Vector2(x, mid_y - sin(ph) * 22.0 * env))
		secondary.append(Vector2(x, mid_y - sin(ph * 2.0 + 0.4) * 9.0 * env))
	victory_wave.draw_polyline(secondary, Color(Scope.CYAN, 0.52), 1.3, true)
	victory_wave.draw_polyline(primary, Scope.AMBER, 2.2, true)
	victory_wave.draw_string(Scope.FONT, Vector2(10.0, 16.0), "SYNC LOCK  ·  PHASE 0.0°", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Scope.AMBER, 0.85))


func _draw_defeat_wave() -> void:
	var r := _draw_wave_box(defeat_wave)
	var mid_y: float = r.size.y * 0.5
	var collapse: float = clampf(_overlay_anim_t / 0.75, 0.0, 1.0)
	var amp: float = lerpf(24.0, 0.0, collapse * collapse)
	var samples: int = 120
	var pts := PackedVector2Array()
	for i in range(samples + 1):
		var u: float = float(i) / float(samples)
		var x: float = u * r.size.x
		var noise: float = sin(u * 47.0 + _overlay_anim_t * 28.0) * 0.55 + sin(u * 113.0 - _overlay_anim_t * 41.0) * 0.45
		var glitch: float = 0.0
		if collapse >= 0.99 and sin(_overlay_anim_t * 9.0) > 0.94 and absf(u - 0.52) < 0.04:
			glitch = 5.0 * sin(u * 90.0)
		pts.append(Vector2(x, mid_y + noise * amp + glitch))
	defeat_wave.draw_polyline(pts, Color(Scope.RED, 0.92), 2.1, true)
	defeat_wave.draw_string(Scope.FONT, Vector2(10.0, 16.0), "CARRIER LOST  ·  0.00 V", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Scope.RED, 0.85))


func _style_bar(bar: ProgressBar, ink: Color) -> void:
	if bar.get_meta(&"ink", Color.TRANSPARENT) != ink:
		bar.set_meta(&"ink", ink)
		bar.queue_redraw()


func _draw_led(bar: ProgressBar) -> void:
	var ink: Color = bar.get_meta(&"ink")
	var count := maxi(1, roundi(bar.size.x / 9.6))
	var step := bar.size.x / count
	bar.draw_rect(Rect2(-Vector2.ONE, bar.size + Vector2.ONE * 2), Scope.GLASS)
	for i in count:
		var cell := Rect2(roundf(i * step), 0, roundf((i + 1) * step) - roundf(i * step) - 2, bar.size.y)
		bar.draw_rect(cell, Scope.SCALE)
		var level := clampf(bar.ratio * count - i, 0, 1)
		if level > 0:
			cell.size.x *= level
			bar.draw_rect(cell, ink)


func _on_player_hp_changed(current_hp: float, max_hp: float) -> void:
	hp_bar.max_value = maxf(max_hp, 1.0)
	hp_bar.value = clampf(current_hp, 0.0, max_hp)
	hp_value.text = "%d/%d" % [int(ceilf(current_hp)), int(roundf(max_hp))]
	var ratio: float = current_hp / maxf(max_hp, 1.0)
	var fill_col: Color = Scope.RED if ratio <= 0.3 else Scope.WHITE
	_style_bar(hp_bar, fill_col)


func _on_player_shield_changed(current_shield: float, max_shield: float, aegis_ready: bool) -> void:
	_last_shield = current_shield
	_last_max_shield = max_shield
	_last_aegis = aegis_ready
	var parts: Array[String] = []
	if current_shield > 0.01:
		parts.append(Locale.tf(&"hud_shield_fmt", [int(roundf(current_shield)), int(roundf(max_shield))]))
	if aegis_ready:
		parts.append(Locale.t(&"hud_aegis"))
	shield_label.text = " ".join(parts)


func _sync_energy_or_overload_visibility() -> void:
	var is_max_tier: bool = GameState.current_tier >= 2
	energy_row.visible = not is_max_tier
	overload_row.visible = is_max_tier


func _on_energy_changed(red_energy: int, blue_energy: int, purple_energy: int, threshold: int) -> void:
	_sync_energy_or_overload_visibility()
	red_bar.max_value = float(threshold)
	blue_bar.max_value = float(threshold)
	purple_bar.max_value = float(threshold)
	red_bar.value = float(mini(red_energy, threshold))
	blue_bar.value = float(mini(blue_energy, threshold))
	purple_bar.value = float(mini(purple_energy, threshold))

	red_value.text = "%d/%d" % [red_energy, threshold]
	blue_value.text = "%d/%d" % [blue_energy, threshold]
	purple_value.text = "%d/%d" % [purple_energy, threshold]


func _on_overload_progress_changed(progress: int, threshold: int, _overclock_remaining: float) -> void:
	_last_ov_prog = progress
	_last_ov_thresh = threshold
	_sync_energy_or_overload_visibility()
	overload_bar.max_value = maxf(float(threshold), 1.0)
	overload_bar.value = clampf(float(progress), 0.0, float(threshold))
	overload_value.text = "%d / %d" % [progress, threshold]
	if _overclock_rem_time <= 0.0:
		overload_stack_label.text = Locale.tf(&"hud_overload_ready_fmt", [threshold])
		overload_stack_label.add_theme_color_override("font_color", Scope.WHITE)


func _on_singularity_overload_triggered(duration: float = 6.0) -> void:
	_overclock_rem_time = duration
	overload_stack_label.text = Locale.tf(&"hud_overload_active_fmt", [_overclock_rem_time])
	overload_stack_label.add_theme_color_override("font_color", Scope.AMBER)
	if not _singularity_banner_shown:
		_singularity_banner_shown = true
		_last_banner_kind = &"singularity"
		_last_banner_form = null
		_show_text_banner(Locale.t(&"hud_banner_singularity"), Scope.AMBER)


func _set_boss_panel_dock(dock: int) -> void:
	_boss_dock = dock
	if dock == BOSS_DOCK_TOP:
		boss_panel.anchor_left = 0.5
		boss_panel.anchor_right = 0.5
		boss_panel.anchor_top = 0.0
		boss_panel.anchor_bottom = 0.0
		boss_panel.offset_left = -230.0
		boss_panel.offset_right = 230.0
		boss_panel.offset_top = 112.0
		boss_panel.offset_bottom = 150.0
		boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		boss_panel.grow_vertical = Control.GROW_DIRECTION_END
	else:
		boss_panel.anchor_left = 0.5
		boss_panel.anchor_right = 0.5
		boss_panel.anchor_top = 1.0
		boss_panel.anchor_bottom = 1.0
		boss_panel.offset_left = -230.0
		boss_panel.offset_right = 230.0
		boss_panel.offset_top = -56.0
		boss_panel.offset_bottom = -18.0
		boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
		boss_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _update_boss_panel_dodge() -> void:
	if _boss_dock_cooldown > 0.0:
		return
	var boss: Node2D = get_tree().get_first_node_in_group(&"boss") as Node2D
	if boss == null or not is_instance_valid(boss) or bool(boss.get("is_dead")):
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var boss_scr: Vector2 = boss.get_global_transform_with_canvas().origin
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null and is_instance_valid(cam):
		boss_scr -= cam.offset * cam.zoom
	var dx: float = absf(boss_scr.x - vp_size.x * 0.5)
	if _boss_dock == BOSS_DOCK_BOTTOM:
		if dx <= 320.0 and boss_scr.y >= vp_size.y - 155.0:
			_set_boss_panel_dock(BOSS_DOCK_TOP)
			_boss_dock_cooldown = 0.5
	else:
		if boss_scr.y <= vp_size.y - 270.0 or dx > 360.0:
			_set_boss_panel_dock(BOSS_DOCK_BOTTOM)
			_boss_dock_cooldown = 0.5


func _get_tutorial_screen_rect() -> Rect2:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var r: Rect2 = tutorial_panel.get_global_rect()
	if r.size.x < 10.0 or r.size.y < 10.0:
		r = Rect2(vp_size.x * 0.5 - 310.0, vp_size.y - 118.0, 620.0, 36.0)
	return r.grow(10.0)


func _world_to_unshaken_screen(world_node: Node2D, cam: Camera2D) -> Vector2:
	var scr: Vector2 = world_node.get_global_transform_with_canvas().origin
	if cam != null and is_instance_valid(cam):
		scr -= cam.offset * cam.zoom
	return scr


func _is_tutorial_occluding_combat() -> bool:
	var tut_rect: Rect2 = _get_tutorial_screen_rect()
	var cam: Camera2D = get_viewport().get_camera_2d()
	if boss_panel.visible and tut_rect.intersects(boss_panel.get_global_rect()):
		return true
	var boss: Node2D = get_tree().get_first_node_in_group(&"boss") as Node2D
	if boss != null and is_instance_valid(boss) and not bool(boss.get("is_dead")):
		var bs: Vector2 = _world_to_unshaken_screen(boss, cam)
		var boss_rect: Rect2 = Rect2(bs - Vector2(82.0, 82.0), Vector2(164.0, 164.0))
		if tut_rect.intersects(boss_rect):
			return true
	var p_node: Node2D = get_tree().get_first_node_in_group(&"player") as Node2D
	if p_node != null and is_instance_valid(p_node):
		var ps: Vector2 = _world_to_unshaken_screen(p_node, cam)
		var p_rect: Rect2 = Rect2(ps - Vector2(36.0, 36.0), Vector2(72.0, 72.0))
		if tut_rect.intersects(p_rect):
			return true
	for hz in get_tree().get_nodes_in_group(&"boss_hazards"):
		if is_instance_valid(hz) and (hz is Node2D):
			var hs: Vector2 = _world_to_unshaken_screen(hz as Node2D, cam)
			var h_rect: Rect2 = Rect2(hs - Vector2(36.0, 36.0), Vector2(72.0, 72.0))
			if tut_rect.intersects(h_rect):
				return true
	return false


func _show_max_tier_hint() -> void:
	_max_tier_hint_shown = true
	_pending_max_tier_hint = false
	_last_tutorial_is_t2 = true
	tutorial_label.text = Locale.t(&"hud_tutorial_t2")
	tutorial_label.add_theme_font_size_override("font_size", 14 if Locale.is_en() else 15)
	tutorial_panel.modulate.a = 1.0
	_tutorial_timer = 6.0
	_tutorial_fading = false
	if _is_tutorial_occluding_combat():
		tutorial_panel.visible = false
		_tutorial_hidden_by_occlusion = true
	else:
		tutorial_panel.visible = true
		_tutorial_hidden_by_occlusion = false


func _on_wave_started(wave_idx: int, _duration: float, _port_name: String) -> void:
	_wave_index = wave_idx
	if _pending_max_tier_hint and not _max_tier_hint_shown:
		_show_max_tier_hint()


func _on_wave_time_updated(wave_idx: int, remaining_time: float, max_enemies: int) -> void:
	_wave_index = wave_idx
	_wave_rem_time = remaining_time
	_wave_max_enemies = max_enemies


func _on_patch_acquired(_patch: Resource) -> void:
	_refresh_patches_corner()


func _update_form_label(form: EvolutionFormData) -> void:
	form_label.text = Locale.tf(&"hud_tier_fmt", [form.tier, Locale.form_name(form)])
	form_label.add_theme_color_override("font_color", Scope.trace_color(form.core_color))


func _on_form_evolved(new_form: Resource) -> void:
	var form: EvolutionFormData = new_form as EvolutionFormData
	if form == null:
		return
	_sync_energy_or_overload_visibility()
	_update_form_label(form)
	if GameState.is_intermission:
		_dismiss_banner()
		if form.tier >= 2 and not _max_tier_hint_shown:
			_pending_max_tier_hint = true
		return
	_last_banner_kind = &"compile"
	_last_banner_form = form
	_show_text_banner(Locale.tf(&"hud_banner_compile_fmt", [Locale.form_name(form)]), Scope.trace_color(form.core_color))
	if form.tier >= 2 and not _max_tier_hint_shown:
		_show_max_tier_hint()


func _show_text_banner(text: String, accent_col: Color) -> void:
	compile_label.text = text
	compile_label.add_theme_color_override("font_color", accent_col)
	compile_banner.visible = true
	compile_banner.modulate.a = 0.0
	compile_banner.scale = Vector2.ONE
	compile_banner.pivot_offset = compile_banner.size * 0.5
	_banner_start_usec = Time.get_ticks_usec()
	_banner_active = true


func _on_detonate_cooldown_changed(remaining: float, duration: float) -> void:
	_last_det_rem = remaining
	_last_det_dur = duration
	detonate_bar.max_value = maxf(duration, 0.01)
	if remaining <= 0.001:
		detonate_bar.value = duration
		if _no_target_timer <= 0.0:
			_refresh_detonate_label()
	else:
		detonate_bar.value = clampf(duration - remaining, 0.0, duration)
		_refresh_detonate_label()


func _on_detonate_failed_no_target() -> void:
	_no_target_timer = 0.45
	_refresh_detonate_label()


func _on_fragment_chain_exploded(_chain_count: int, _world_pos: Vector2) -> void:
	if tutorial_panel.visible:
		_tutorial_fading = true


func _boss_phase_label(phase: int) -> String:
	return Locale.boss_phase(phase)


func _dismiss_banner() -> void:
	_banner_active = false
	compile_banner.visible = false
	compile_banner.modulate.a = 0.0


func _on_intermission_started(_wave_cleared_index: int) -> void:
	_dismiss_banner()
	tutorial_panel.visible = false
	_tutorial_hidden_by_occlusion = false


func _on_boss_spawned(p_name: String, max_hp: float) -> void:
	_dismiss_banner()
	_boss_name = p_name
	_boss_phase = 1
	_set_boss_panel_dock(BOSS_DOCK_BOTTOM)
	_boss_dock_cooldown = 0.0
	boss_panel.visible = true
	boss_hp_bar.max_value = maxf(max_hp, 1.0)
	boss_hp_bar.value = max_hp
	boss_name_label.text = "%s [%s]" % [Locale.boss_name(_boss_name), _boss_phase_label(1)]
	boss_hp_value.text = "%d / %d" % [int(ceilf(max_hp)), int(roundf(max_hp))]
	# 停靠在底部居中安全位（动态避让），不遮挡上方 Boss 本体与预警


func _on_boss_hp_changed(current_hp: float, max_hp: float, phase: int) -> void:
	_boss_phase = phase
	boss_hp_bar.max_value = maxf(max_hp, 1.0)
	boss_hp_bar.value = clampf(current_hp, 0.0, max_hp)
	boss_name_label.text = "%s [%s]" % [Locale.boss_name(_boss_name), _boss_phase_label(phase)]
	boss_hp_value.text = "%d / %d" % [int(ceilf(current_hp)), int(roundf(max_hp))]
	var fill_col: Color = Scope.AMBER if phase < 3 else Scope.RED
	_style_bar(boss_hp_bar, fill_col)


func _on_boss_phase_changed(phase: int) -> void:
	_boss_phase = phase
	boss_name_label.text = "%s [%s]" % [Locale.boss_name(_boss_name), _boss_phase_label(phase)]


func _on_boss_defeated() -> void:
	boss_panel.visible = false


func _build_result_text() -> String:
	var secs: int = int(GameState.elapsed_time)
	var form_name: String = Locale.form_name(GameState.current_form)
	return Locale.tf(&"result_stats_fmt", [
		GameState.current_wave,
		GameState.MAX_WAVES,
		form_name,
		GameState.total_kills,
		GameState.max_chain_count,
		secs / 60,
		secs % 60,
	])


func _build_patches_text() -> String:
	var lines: Array[String] = GameState.get_patches_summary_lines()
	if lines.is_empty():
		return Locale.t(&"result_patches_none")
	return Locale.t(&"result_patches_prefix") + "  ·  ".join(lines)


func _on_retry_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	var main_node: Node = get_parent()
	if main_node != null and main_node.has_method(&"restart_run"):
		main_node.call(&"restart_run")
	else:
		get_tree().paused = false
		Engine.time_scale = 1.0
		GameState.reset_run()
		get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func _on_menu_pressed() -> void:
	AudioManager.play_sfx(&"ui_click", 1.0, -10.0)
	var main_node: Node = get_parent()
	if main_node != null and main_node.has_method(&"return_to_main_menu"):
		main_node.call(&"return_to_main_menu")
	else:
		get_tree().paused = false
		Engine.time_scale = 1.0
		GameState.reset_run()
		get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")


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


func _on_player_died() -> void:
	boss_panel.visible = false
	tutorial_panel.visible = false
	_tutorial_hidden_by_occlusion = false
	_overlay_anim_t = 0.0
	game_over_overlay.visible = true
	game_over_stats.text = _build_result_text()
	game_over_patches.text = _build_patches_text()
	game_over_overlay.queue_redraw()
	defeat_wave.queue_redraw()
	_request_focus(go_retry_btn)


func _on_game_victory() -> void:
	boss_panel.visible = false
	tutorial_panel.visible = false
	_tutorial_hidden_by_occlusion = false
	_overlay_anim_t = 0.0
	victory_overlay.visible = true
	victory_stats.text = _build_result_text()
	victory_patches.text = _build_patches_text()
	victory_overlay.queue_redraw()
	victory_wave.queue_redraw()
	_request_focus(vic_retry_btn)
