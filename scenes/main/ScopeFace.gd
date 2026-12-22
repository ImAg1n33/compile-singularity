extends Control

const Scope := preload("res://scenes/ui/Scope.gd")


var boss_active := false


func _ready() -> void:
	SignalBus.boss_spawned.connect(_on_boss_spawned)
	SignalBus.boss_defeated.connect(_on_boss_defeated)


func _on_boss_spawned(_name: String, _max_hp: float) -> void:
	boss_active = true
	queue_redraw()


func _on_boss_defeated() -> void:
	boss_active = false
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Scope.GLASS)
	var center := size / 2
	Scope.polar(self, center, center - Vector2(42, 42), 72.0, ceili(center.length() / 72.0))
	Scope.brackets(self, size, Vector2(312, 95))
	for side in [-1, 1]:
		Scope.ruler(self, center + Vector2(-260, side * (center.y - 12)), 520, Vector2(0, -side), side > 0 and not boss_active)
		Scope.ruler(self, center + Vector2(side * (center.x - 12), -210), 420, Vector2(-side, 0))
