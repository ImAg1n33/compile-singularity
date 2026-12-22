extends RefCounted

const GLASS := Color("#070D0C")
const GRID := Color("#162C27")
const SCALE := Color("#284A42")
const WHITE := Color("#E8FFF8")
const RED := Color("#FF4D5A")
const CYAN := Color("#2CE8F5")
const VIOLET := Color("#C76BFF")
const AMBER := Color("#F7C95C")
const FONT := preload("res://assets/fonts/NotoSansSC-Subset.otf")


static func channel(id: int) -> Color:
	match id:
		1: return RED
		2: return CYAN
		3: return VIOLET
	return WHITE


static func trace_color(source: Color) -> Color:
	if source.g > 0.72 and source.r > 0.8:
		return AMBER if source.b < 0.68 else WHITE
	if source.r > source.b:
		return RED
	return VIOLET if source.r > 0.45 else CYAN


static func polar(face: CanvasItem, center: Vector2, extent: Vector2, pitch: float, rings: int) -> void:
	for n in range(1, rings + 1):
		var radius := n * pitch
		var ink := SCALE if n % 3 == 0 else GRID
		if n > 5:
			ink = Color(GRID, 0.65)
		if n > 1 or rings <= 5:
			face.draw_arc(center, radius, 0, TAU, 256, ink, 0.7, true)
	for i in 12:
		var v := Vector2.from_angle(TAU * i / 12.0)
		var axial := i % 3 == 0
		var reach := (extent.x if i % 6 == 0 else extent.y) if axial else pitch * rings
		face.draw_line(center + v * 12, center + v * reach, SCALE if axial else GRID, -1.0)
		if axial:
			for j in range(1, int(reach / 12.0) + 1):
				var p := center + v * j * 12
				var tick := v.orthogonal() * (7 if j % 5 == 0 else 3)
				face.draw_line(p - tick, p + tick, SCALE)


static func ruler(face: CanvasItem, start: Vector2, length: float, inward: Vector2, numbers := true) -> void:
	var axis := Vector2.RIGHT if inward.x == 0 else Vector2.DOWN
	face.draw_line(start, start + axis * length, SCALE)
	for i in 101:
		var p := (start + axis * (length * i / 100.0)).round()
		var major := i % 10 == 0
		face.draw_line(p, p + inward * (11 if major else (7 if i % 5 == 0 else 4)), SCALE)
		if major and numbers:
			var label := p + inward * 22 + Vector2(-13, 4)
			face.draw_string(FONT, label, str(i), HORIZONTAL_ALIGNMENT_CENTER, 26, 11, Color(WHITE, 0.48))


static func brackets(face: CanvasItem, size: Vector2, arm: Vector2) -> void:
	for x in [-1, 1]:
		for y in [-1, 1]:
			var p := size / 2 + (size / 2 - Vector2(16, 16)) * Vector2(x, y)
			face.draw_line(p, p - Vector2(x * arm.x, 0), SCALE)
			face.draw_line(p, p - Vector2(0, y * arm.y), SCALE)


static func reticle(face: CanvasItem, center: Vector2, radius: float, ink: Color, phase: float) -> void:
	for i in 4:
		var a := phase + i * PI / 2
		face.draw_arc(center, radius, a + 0.2, a + 1.37, 12, ink, 1.6, true)
