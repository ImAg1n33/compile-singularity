extends Area2D

const Scope := preload("res://scenes/ui/Scope.gd")
const WARN_ORANGE := Color("#FF5A36")
const WARN_RING := Color("#FF7A4D")
const CORE_HOT := Color("#FFF4D6")

var direction: Vector2 = Vector2.RIGHT
var speed: float = 175.0
var damage: float = 10.0
var bullet_color: Color = Color("#00E5FF")
var lifetime: float = 4.5

var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group(&"enemy_bullets")
	collision_layer = 16 # layer 5: enemy_projectiles
	collision_mask = 3   # layer 1 (walls) | layer 2 (player)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	queue_redraw()


func setup(p_direction: Vector2, p_speed: float = 175.0, p_damage: float = 10.0, p_color: Color = Color("#00E5FF")) -> void:
	direction = p_direction.normalized() if p_direction.length_squared() > 0.001 else Vector2.RIGHT
	speed = p_speed
	damage = p_damage
	bullet_color = p_color
	rotation = direction.angle()
	# 延迟至定位完成后再开启物理碰撞检测，防止首帧原点误伤
	set_deferred(&"monitoring", true)
	queue_redraw()


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	_elapsed += delta
	if _elapsed >= lifetime:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group(&"player") and body.has_method(&"take_damage"):
		body.call(&"take_damage", damage)
		queue_free()
	elif body is StaticBody2D:
		queue_free()


func _on_area_entered(area: Area2D) -> void:
	var owner_node: Node = area.get_parent()
	if owner_node != null and owner_node.is_in_group(&"player") and owner_node.has_method(&"take_damage"):
		owner_node.call(&"take_damage", damage)
		queue_free()


func _draw() -> void:
	# High-contrast enemy hazard silhouette: dark separation halo + warm-orange outer ring + bright hot core + short tail.
	draw_line(Vector2(-20.0, 0.0), Vector2(-3.0, 0.0), Color(WARN_ORANGE, 0.48), 5.5, true)
	draw_line(Vector2(-13.0, 0.0), Vector2(-2.0, 0.0), Color(Scope.AMBER, 0.80), 2.2, true)
	draw_circle(Vector2.ZERO, 9.5, Color(Scope.GLASS, 0.85))
	draw_circle(Vector2.ZERO, 7.6, WARN_ORANGE)
	var tip := PackedVector2Array([Vector2(11.5, 0.0), Vector2(4.5, -5.2), Vector2(4.5, 5.2)])
	draw_colored_polygon(tip, WARN_ORANGE)
	draw_arc(Vector2.ZERO, 8.2, 0.0, TAU, 20, WARN_RING, 1.8, true)
	draw_circle(Vector2(0.8, 0.0), 4.4, CORE_HOT)
	draw_circle(Vector2(1.2, 0.0), 2.1, Color.WHITE)
