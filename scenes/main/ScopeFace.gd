extends Control

const Scope := preload("res://scenes/ui/Scope.gd")

var boss_active := false
var _position := Vector2i.ZERO
@onready var _player: Node2D = $"../../Player"


func _ready() -> void:
	SignalBus.boss_spawned.connect(_on_boss_spawned)
	SignalBus.boss_defeated.connect(_on_boss_defeated)


func _on_boss_spawned(_name: String, _max_hp: float) -> void:
	boss_active = true
	queue_redraw()


func _on_boss_defeated() -> void:
	boss_active = false
	queue_redraw()


func _process(_delta: float) -> void:
	# Track actual movement, never shake or camera interpolation.
	var next := Vector2i(_player.global_position.round())
	if next != _position:
		_position = next
		queue_redraw()


func _draw() -> void:
	var center := size / 2
	Scope.brackets(self, size, Vector2(312, 95))
	for side in [-1, 1]:
		Scope.ruler(self, center + Vector2(-260, side * (center.y - 12)), 520,
				Vector2(0, -side), _position.x, side > 0 and not boss_active)
		Scope.ruler(self, center + Vector2(side * (center.x - 12), -210), 420,
				Vector2(-side, 0), _position.y)
