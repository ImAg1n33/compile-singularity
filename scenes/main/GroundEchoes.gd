extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")
const LIFETIME := 2.5

class Echo:
	var center: Vector2
	var radius: float
	var ink: Color
	var age := 0.0

var _echoes: Array[Echo] = []


func _ready() -> void:
	set_process(false)
	SignalBus.enemy_killed.connect(_on_enemy_killed)
	SignalBus.fragment_chain_exploded.connect(_on_fragment_exploded)


func _on_enemy_killed(enemy: Node2D, channel: int, _source: StringName) -> void:
	_add_echo(enemy.global_position, 23.0, Scope.channel(channel))


func _on_fragment_exploded(_count: int, world_pos: Vector2) -> void:
	_add_echo(world_pos, 49.0, Scope.WHITE)


func _add_echo(world_pos: Vector2, radius: float, ink: Color) -> void:
	var echo := Echo.new()
	echo.center = to_local(world_pos)
	echo.radius = radius
	echo.ink = ink
	_echoes.append(echo)
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	for echo in _echoes:
		echo.age += delta
	while not _echoes.is_empty() and _echoes[0].age >= LIFETIME:
		_echoes.pop_front()
	if _echoes.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for echo in _echoes:
		var fade := 1.0 - smoothstep(0.0, LIFETIME, echo.age)
		var alpha := 0.036 if echo.ink == Scope.WHITE else 0.07
		draw_arc(echo.center, echo.radius, 0, TAU, 48, Color(echo.ink, alpha * fade), 1.1, true)
