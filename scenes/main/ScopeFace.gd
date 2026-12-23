extends Control

const Scope := preload("res://scenes/ui/Scope.gd")
const HURT_FLASH_DURATION: float = 0.16

var boss_active := false
var _position := Vector2i.ZERO
var _last_hp: float = -1.0
var _hurt_flash: float = 0.0
@onready var _player: Node2D = get_node_or_null("../../Player") as Node2D


func _ready() -> void:
	SignalBus.boss_spawned.connect(_on_boss_spawned)
	SignalBus.boss_defeated.connect(_on_boss_defeated)
	SignalBus.player_hp_changed.connect(_on_player_hp_changed)
	SignalBus.wave_started.connect(_on_wave_started)


func _exit_tree() -> void:
	if SignalBus.boss_spawned.is_connected(_on_boss_spawned):
		SignalBus.boss_spawned.disconnect(_on_boss_spawned)
	if SignalBus.boss_defeated.is_connected(_on_boss_defeated):
		SignalBus.boss_defeated.disconnect(_on_boss_defeated)
	if SignalBus.player_hp_changed.is_connected(_on_player_hp_changed):
		SignalBus.player_hp_changed.disconnect(_on_player_hp_changed)
	if SignalBus.wave_started.is_connected(_on_wave_started):
		SignalBus.wave_started.disconnect(_on_wave_started)


func _on_wave_started(_wave_index: int, _duration: float, _port_name: String) -> void:
	if _wave_index == 1:
		_hurt_flash = 0.0
		_last_hp = -1.0
		queue_redraw()


func _on_boss_spawned(_name: String, _max_hp: float) -> void:
	boss_active = true
	queue_redraw()


func _on_boss_defeated() -> void:
	boss_active = false
	queue_redraw()


func _on_player_hp_changed(current_hp: float, _max_hp: float) -> void:
	if _last_hp > 0.0 and current_hp < _last_hp - 0.01:
		_hurt_flash = HURT_FLASH_DURATION
		queue_redraw()
	_last_hp = current_hp


func _process(delta: float) -> void:
	var dirty := false
	if _hurt_flash > 0.0:
		_hurt_flash = maxf(_hurt_flash - delta, 0.0)
		dirty = true
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node2D
	if is_instance_valid(_player):
		# Track actual movement, never shake or camera interpolation.
		var next := Vector2i(_player.global_position.round())
		if next != _position:
			_position = next
			dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	var center := size / 2
	Scope.brackets(self, size, Vector2(312, 95))
	for side in [-1, 1]:
		Scope.ruler(self, center + Vector2(-260, side * (center.y - 12)), 520,
				Vector2(0, -side), _position.x, side > 0 and not boss_active)
		Scope.ruler(self, center + Vector2(side * (center.x - 12), -210), 420,
				Vector2(-side, 0), _position.y)
	if _hurt_flash > 0.0:
		var frac := clampf(_hurt_flash / HURT_FLASH_DURATION, 0.0, 1.0)
		var alert_col := Color(Scope.RED, 0.92 * frac)
		var border_col := Color(Scope.RED, 0.55 * frac)
		draw_rect(Rect2(Vector2(12, 12), size - Vector2(24, 24)), border_col, false, 2.0)
		for x in [-1, 1]:
			for y in [-1, 1]:
				var corner := center + (center - Vector2(12, 12)) * Vector2(x, y)
				draw_line(corner, corner - Vector2(x * 180.0, 0.0), alert_col, 3.2)
				draw_line(corner, corner - Vector2(0.0, y * 72.0), alert_col, 3.2)
