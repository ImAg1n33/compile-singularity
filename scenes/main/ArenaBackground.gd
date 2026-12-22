extends Node2D

const Scope := preload("res://scenes/ui/Scope.gd")

var firewall_inset_ratio: float = 0.0
var _pulse_time := 0.0


func set_firewall_inset(ratio: float) -> void:
	firewall_inset_ratio = clampf(ratio, 0.0, 0.35)
	queue_redraw()


func _process(delta: float) -> void:
	if firewall_inset_ratio > 0.001:
		_pulse_time += delta * 8.5
		queue_redraw()


func _draw() -> void:
	var half: Vector2 = GameState.ARENA_HALF_SIZE
	draw_rect(Rect2(-half, half * 2), Scope.SCALE, false, 2.0)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var p := half * Vector2(x, y)
			draw_line(p, p - Vector2(36 * x, 0), Scope.WHITE, 2)
			draw_line(p, p - Vector2(0, 36 * y), Scope.WHITE, 2)

	if firewall_inset_ratio > 0.001:
		var safe_half: Vector2 = half * (1.0 - firewall_inset_ratio)
		var danger_col := Color(Scope.RED, 0.18)
		var stripe_col := Color(Scope.RED, 0.32)
		var border_col := Scope.RED
		var pulse := 0.85 + 0.15 * sin(_pulse_time)

		var top_rect: Rect2 = Rect2(Vector2(-half.x, -half.y), Vector2(half.x * 2.0, half.y - safe_half.y))
		var bot_rect: Rect2 = Rect2(Vector2(-half.x, safe_half.y), Vector2(half.x * 2.0, half.y - safe_half.y))
		var left_rect: Rect2 = Rect2(Vector2(-half.x, -safe_half.y), Vector2(half.x - safe_half.x, safe_half.y * 2.0))
		var right_rect: Rect2 = Rect2(Vector2(safe_half.x, -safe_half.y), Vector2(half.x - safe_half.x, safe_half.y * 2.0))

		draw_rect(top_rect, Color(danger_col.r, danger_col.g, danger_col.b, danger_col.a * pulse), true)
		draw_rect(bot_rect, Color(danger_col.r, danger_col.g, danger_col.b, danger_col.a * pulse), true)
		draw_rect(left_rect, Color(danger_col.r, danger_col.g, danger_col.b, danger_col.a * pulse), true)
		draw_rect(right_rect, Color(danger_col.r, danger_col.g, danger_col.b, danger_col.a * pulse), true)

		# 警戒斜纹
		var step: float = 48.0
		var sx: float = -half.x - 160.0
		var top_h: float = half.y - safe_half.y
		while sx <= half.x + 160.0:
			var x0_t: float = clampf(sx, -half.x, half.x)
			var x1_t: float = clampf(sx + top_h, -half.x, half.x)
			if x1_t > x0_t:
				draw_line(Vector2(x0_t, -half.y), Vector2(x1_t, -safe_half.y), stripe_col, 2.0)
				draw_line(Vector2(x0_t, safe_half.y), Vector2(x1_t, half.y), stripe_col, 2.0)
			sx += step

		var side_w: float = half.x - safe_half.x
		var sy: float = -safe_half.y - 160.0
		while sy <= safe_half.y + 160.0:
			var y0_s: float = clampf(sy, -safe_half.y, safe_half.y)
			var y1_s: float = clampf(sy + side_w, -safe_half.y, safe_half.y)
			if y1_s > y0_s:
				draw_line(Vector2(-half.x, y0_s), Vector2(-safe_half.x, y1_s), stripe_col, 2.0)
				draw_line(Vector2(safe_half.x, y0_s), Vector2(half.x, y1_s), stripe_col, 2.0)
			sy += step

		var safe_rect: Rect2 = Rect2(-safe_half, safe_half * 2.0)
		draw_rect(safe_rect, Color(Scope.RED, 0.15), false, 9.0)
		draw_rect(safe_rect, border_col, false, 3.2)
