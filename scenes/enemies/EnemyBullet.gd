extends Area2D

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
	var hdr: Color = Color(bullet_color.r * 2.0, bullet_color.g * 2.0, bullet_color.b * 2.0, 1.0)
	var trail_col: Color = Color(bullet_color.r * 1.4, bullet_color.g * 1.4, bullet_color.b * 1.4, 0.48)
	draw_line(Vector2(-16.0, 0.0), Vector2(-3.0, 0.0), trail_col, 4.0, true)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(10.0, 0.0),
		Vector2(0.0, -5.5),
		Vector2(-7.0, 0.0),
		Vector2(0.0, 5.5),
	])
	draw_colored_polygon(pts, hdr)
	draw_circle(Vector2(1.0, 0.0), 2.5, Color(2.2, 2.2, 2.2, 1.0))
