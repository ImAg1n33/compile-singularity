extends Node2D

const GRID_STEP: float = 60.0
const MAJOR_GRID_STEP: float = 300.0

var _scan_offset: float = 0.0
var firewall_inset_ratio: float = 0.0


func set_firewall_inset(ratio: float) -> void:
	firewall_inset_ratio = clampf(ratio, 0.0, 0.35)
	queue_redraw()


func _process(delta: float) -> void:
	_scan_offset = fmod(_scan_offset + delta * 34.0, MAJOR_GRID_STEP)
	queue_redraw()


func _draw() -> void:
	var half: Vector2 = GameState.ARENA_HALF_SIZE
	var outer_margin: float = 700.0
	# 深空底板
	draw_rect(
		Rect2(-half - Vector2(outer_margin, outer_margin), (half + Vector2(outer_margin, outer_margin)) * 2.0),
		GameState.COLOR_BG,
		true
	)

	# 暗网格细线 #151D30
	var minor_col: Color = GameState.COLOR_GRID
	var major_col: Color = Color(0.125, 0.17, 0.28, 0.95)

	var x: float = -half.x
	while x <= half.x + 0.1:
		var is_major_x: bool = is_zero_approx(fmod(absf(x), MAJOR_GRID_STEP))
		draw_line(Vector2(x, -half.y), Vector2(x, half.y), major_col if is_major_x else minor_col, 1.5 if is_major_x else 1.0)
		x += GRID_STEP

	var y: float = -half.y
	while y <= half.y + 0.1:
		var is_major_y: bool = is_zero_approx(fmod(absf(y), MAJOR_GRID_STEP))
		draw_line(Vector2(-half.x, y), Vector2(half.x, y), major_col if is_major_y else minor_col, 1.5 if is_major_y else 1.0)
		y += GRID_STEP

	# 极其克制的动态扫描线
	var scan_y: float = -half.y + fmod(_scan_offset * 4.0, half.y * 2.0)
	draw_line(Vector2(-half.x, scan_y), Vector2(half.x, scan_y), Color(0.0, 0.85, 1.0, 0.055), 2.0)

	# 竞技场中心十字基准标记
	draw_arc(Vector2.ZERO, 96.0, 0.0, TAU, 48, Color(0.22, 0.34, 0.55, 0.22), 1.5, true)
	draw_line(Vector2(-24.0, 0.0), Vector2(24.0, 0.0), Color(0.32, 0.48, 0.72, 0.3), 1.5)
	draw_line(Vector2(0.0, -24.0), Vector2(0.0, 24.0), Color(0.32, 0.48, 0.72, 0.3), 1.5)

	# 竞技场霓虹边界框
	var border_rect: Rect2 = Rect2(-half, half * 2.0)
	draw_rect(border_rect, Color(0.18, 0.48, 0.95, 0.18), false, 10.0)
	draw_rect(border_rect, Color(0.38, 0.88, 1.45, 0.92), false, 3.0)

	# 四角强化括号标记
	var bracket: float = 42.0
	var bc: Color = Color(0.95, 1.25, 1.65, 0.95)
	var tl: Vector2 = -half
	var tr: Vector2 = Vector2(half.x, -half.y)
	var br: Vector2 = half
	var bl: Vector2 = Vector2(-half.x, half.y)
	draw_polyline(PackedVector2Array([tl + Vector2(0.0, bracket), tl, tl + Vector2(bracket, 0.0)]), bc, 4.0)
	draw_polyline(PackedVector2Array([tr + Vector2(-bracket, 0.0), tr, tr + Vector2(0.0, bracket)]), bc, 4.0)
	draw_polyline(PackedVector2Array([br + Vector2(0.0, -bracket), br, br + Vector2(-bracket, 0.0)]), bc, 4.0)
	draw_polyline(PackedVector2Array([bl + Vector2(bracket, 0.0), bl, bl + Vector2(0.0, -bracket)]), bc, 4.0)

	# M3 P3 收缩防火墙危险区（高亮红边 + 警戒斜纹）
	if firewall_inset_ratio > 0.001:
		var safe_half: Vector2 = half * (1.0 - firewall_inset_ratio)
		var danger_col: Color = Color(1.0, 0.14, 0.28, 0.24)
		var stripe_col: Color = Color(1.5, 0.22, 0.36, 0.32)
		var border_col: Color = Color(2.1, 0.28, 0.42, 0.92)
		var pulse: float = 0.85 + 0.15 * sin(_scan_offset * 0.25)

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
		draw_rect(safe_rect, Color(1.4, 0.14, 0.28, 0.35), false, 9.0)
		draw_rect(safe_rect, border_col, false, 3.2)
