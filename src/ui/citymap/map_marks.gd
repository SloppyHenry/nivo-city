class_name MapMarks
extends RefCounted
## Strokes shared by the city maps: route, goal, player, home, car and halo text. Sizes are
## pixels of the 640 × 360 interface.

const ROUTE_WIDTH := 2.4


## The route along the pixels [param line].
static func route(item: CanvasItem, line: PackedVector2Array) -> void:
	if line.size() < 2:
		return
	for glow: Vector2 in [Vector2(3.0, 0.14), Vector2(2.0, 0.2)]:
		item.draw_polyline(line, Color(MapPalette.ROUTE, glow.y), ROUTE_WIDTH * glow.x, true)
	item.draw_polyline(line, Color(MapPalette.HALO, 0.9), ROUTE_WIDTH + 1.3, true)
	item.draw_polyline(line, MapPalette.ROUTE, ROUTE_WIDTH, true)


## The goal: a pin with a flag, its tip on [param at].
static func goal(item: CanvasItem, at: Vector2, color := MapPalette.ROUTE) -> void:
	var middle := at - Vector2(0.0, 8.0)
	for step: Array in [[1.2, MapPalette.HALO], [0.0, color]]:
		var more: float = step[0]
		var tip := PackedVector2Array(
			[middle + Vector2(-4.6 - more, 2.6), middle + Vector2(4.6 + more, 2.6), at]
		)
		tip[2].y += more * 1.4
		item.draw_colored_polygon(tip, step[1])
		item.draw_circle(middle, 5.5 + more, step[1], true, -1.0, true)
	UiIcon.draw_on(item, &"flag", Rect2(middle - Vector2(3.5, 3.5), Vector2(7, 7)), MapPalette.HALO)


## The player at [param at], looking along [param angle] (0 = up).
static func player(item: CanvasItem, at: Vector2, angle: float) -> void:
	item.draw_circle(at, 11.0, Color(NeonPalette.NEON_CYAN, 0.1), true, -1.0, true)
	item.draw_circle(at, 7.5, Color(NeonPalette.NEON_CYAN, 0.18), true, -1.0, true)
	var shape := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -6), Vector2(4.6, 4.6), Vector2(0, 2.4), Vector2(-4.6, 4.6)]:
		shape.append(at + p.rotated(angle))
	var rim := shape.duplicate()
	rim.append(rim[0])
	item.draw_polyline(rim, MapPalette.HALO, 2.4, true)
	item.draw_colored_polygon(shape, MapPalette.TEXT)


## A round badge with icon [param icon].
static func badge(
	item: CanvasItem, at: Vector2, radius: float, icon: StringName, color: Color
) -> void:
	item.draw_circle(at, radius, Color(MapPalette.PANEL, 0.96), true, -1.0, true)
	item.draw_arc(at, radius, 0.0, TAU, 28, color, 0.9, true)
	var half := Vector2.ONE * radius * 0.68
	UiIcon.draw_on(item, icon, Rect2(at - half, half * 2.0), color)


## [param words] with a dark halo; [param at] is the baseline of its left end.
static func text(
	item: CanvasItem, words: String, at: Vector2, px: int, color: Color, halo := MapPalette.HALO
) -> void:
	var font := face()
	item.draw_string_outline(
		font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, Color(halo, 0.9)
	)
	item.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


static func width(words: String, px: int) -> float:
	return face().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func face() -> Font:
	var font: Font = UiFonts.sans_medium()
	return font if font != null else ThemeDB.fallback_font
