extends Node2D

const MAIN_MENU_PATH: String = "res://scenes/ui/MainMenu.tscn"

var _timescale_remaining: float = 0.0
var _timescale_active: bool = false
var _firewall_inset: float = 0.0

@onready var arena_background: Node2D = $ArenaBackground
@onready var spawner: Node2D = $TestSpawner
@onready var intermission_ui: CanvasLayer = $IntermissionUI
@onready var player: Node2D = $Player
@onready var camera: Camera2D = $Camera2D
@onready var enemies_container: Node = $EnemiesContainer
@onready var projectiles_container: Node = $ProjectilesContainer
@onready var fragments_container: Node = $FragmentsContainer


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_firewall_inset = 0.0
	SignalBus.hitstop_requested.connect(_on_hitstop_requested)
	SignalBus.wave_cleared.connect(_on_wave_cleared)
	SignalBus.intermission_completed.connect(_on_intermission_completed)
	SignalBus.boss_firewall_changed.connect(_on_boss_firewall_changed)
	SignalBus.boss_defeated.connect(_on_boss_defeated)
	SignalBus.m2_victory.connect(_on_m2_victory)

	# 启动第 1 波（固定三色均衡，保留 M1 前 15s 平缓曲线）
	spawner.call(&"start_wave", 1, GameState.active_port)


func _exit_tree() -> void:
	if SignalBus.hitstop_requested.is_connected(_on_hitstop_requested):
		SignalBus.hitstop_requested.disconnect(_on_hitstop_requested)
	if SignalBus.wave_cleared.is_connected(_on_wave_cleared):
		SignalBus.wave_cleared.disconnect(_on_wave_cleared)
	if SignalBus.intermission_completed.is_connected(_on_intermission_completed):
		SignalBus.intermission_completed.disconnect(_on_intermission_completed)
	if SignalBus.boss_firewall_changed.is_connected(_on_boss_firewall_changed):
		SignalBus.boss_firewall_changed.disconnect(_on_boss_firewall_changed)
	if SignalBus.boss_defeated.is_connected(_on_boss_defeated):
		SignalBus.boss_defeated.disconnect(_on_boss_defeated)
	if SignalBus.m2_victory.is_connected(_on_m2_victory):
		SignalBus.m2_victory.disconnect(_on_m2_victory)
	get_tree().paused = false
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _timescale_active:
		var unscaled_delta: float = delta / maxf(Engine.time_scale, 0.001)
		_timescale_remaining = maxf(_timescale_remaining - unscaled_delta, 0.0)
		if _timescale_remaining <= 0.0001:
			Engine.time_scale = 1.0
			_timescale_remaining = 0.0
			_timescale_active = false

	# P3 收缩防火墙持续伤害判定（不锁死玩家移动，正常走 0.6s 无敌帧）
	if _firewall_inset > 0.001 and not GameState.is_game_over and not GameState.is_victory and not GameState.is_intermission:
		if is_instance_valid(player):
			var safe_half: Vector2 = GameState.ARENA_HALF_SIZE * (1.0 - _firewall_inset)
			if absf(player.global_position.x) > safe_half.x or absf(player.global_position.y) > safe_half.y:
				if player.has_method(&"take_damage"):
					player.call(&"take_damage", 10.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_restart"):
		restart_run()


func restart_run() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_timescale_remaining = 0.0
	_timescale_active = false
	_firewall_inset = 0.0
	GameState.reset_run()
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func return_to_main_menu() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	_timescale_remaining = 0.0
	_timescale_active = false
	_firewall_inset = 0.0
	GameState.reset_run()
	get_tree().change_scene_to_file(MAIN_MENU_PATH)


func _clear_group(group_name: StringName) -> void:
	for node in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(node):
			node.queue_free()


func _clear_projectiles_and_fragments() -> void:
	for child in projectiles_container.get_children():
		child.queue_free()
	for child in fragments_container.get_children():
		child.queue_free()
	_clear_group(&"enemy_bullets")
	_clear_group(&"boss_hazards")
	_clear_group(&"friendly_minions")
	_clear_group(&"hammer_debris")
	GameState.pending_friendly_minions = 0
	GameState.spawn_epoch += 1


func _on_wave_cleared(wave_index: int) -> void:
	Engine.time_scale = 1.0
	_timescale_remaining = 0.0
	_timescale_active = false
	GameState.current_wave = wave_index
	GameState.is_intermission = true
	spawner.call(&"stop_wave")
	_clear_group(&"enemies")
	_clear_projectiles_and_fragments()
	SignalBus.intermission_started.emit(wave_index)
	intermission_ui.call(&"open_intermission", wave_index)


func _on_intermission_completed(selected_port: Resource) -> void:
	var port: PortNodeData = selected_port as PortNodeData
	_clear_group(&"enemies")
	_clear_projectiles_and_fragments()
	GameState.is_intermission = false

	# 进场端口词条：「系统修复」立即恢复 30% 最大生命
	if port != null and port.affix_id == &"system_repair" and is_instance_valid(player):
		player.call(&"heal", float(player.get("max_hp")) * 0.3)

	var next_wave: int = GameState.current_wave + 1
	var cfg: Dictionary = GameState.get_wave_config(next_wave)
	if bool(cfg.get("is_boss", false)) and is_instance_valid(player):
		var boss_pos: Vector2 = spawner.BOSS_SPAWN_POS if "BOSS_SPAWN_POS" in spawner else Vector2(0.0, -290.0)
		var safe_dist: float = float(spawner.BOSS_SAFE_ENTRY_DIST) if "BOSS_SAFE_ENTRY_DIST" in spawner else 280.0
		if player.global_position.distance_to(boss_pos) < safe_dist:
			player.global_position = Vector2.ZERO
			if player is CharacterBody2D:
				(player as CharacterBody2D).velocity = Vector2.ZERO
			if is_instance_valid(camera) and camera.has_method(&"snap_to_target"):
				camera.call(&"snap_to_target")

	spawner.call(&"start_wave", next_wave, port)
	if is_instance_valid(player) and player.has_method(&"flush_pending_intermission_fx"):
		player.call(&"flush_pending_intermission_fx")
	GameState.flush_pending_combat_triggers()


func _on_boss_firewall_changed(inset_ratio: float) -> void:
	_firewall_inset = clampf(inset_ratio, 0.0, 0.35)
	if is_instance_valid(arena_background) and arena_background.has_method(&"set_firewall_inset"):
		arena_background.call(&"set_firewall_inset", _firewall_inset)


func _on_boss_defeated() -> void:
	Engine.time_scale = 1.0
	_timescale_remaining = 0.0
	_timescale_active = false
	_firewall_inset = 0.0
	if is_instance_valid(arena_background) and arena_background.has_method(&"set_firewall_inset"):
		arena_background.call(&"set_firewall_inset", 0.0)
	spawner.call(&"stop_wave")
	_clear_group(&"enemy_bullets")
	_clear_group(&"boss_hazards")


func _on_m2_victory() -> void:
	_on_boss_defeated()


func _on_hitstop_requested(duration: float, scale_value: float) -> void:
	var clamped_dur: float = maxf(duration, 0.0)
	if clamped_dur <= 0.0:
		return
	if not _timescale_active:
		Engine.time_scale = clampf(scale_value, 0.04, 1.0)
		_timescale_remaining = clamped_dur
		_timescale_active = true
	else:
		if scale_value < Engine.time_scale:
			Engine.time_scale = clampf(scale_value, 0.04, 1.0)
		_timescale_remaining = maxf(_timescale_remaining, clamped_dur)
