class_name HudSheen
extends RefCounted
## Corner sheen of a glass panel: the rounded edge lights up at the top-left and
## bottom-right corner and fades out along the sides, as if light caught the glass.
## Drawn on the panel itself (under its content) via [method attach].

const REACH := 0.45  ## share of each side the light runs along
const STEPS := 6

const META := &"hud_sheen"


## Lets [param panel] draw the sheen in the colour of its [param edge]. Safe to call
## again on restyle; [param shown] false hides it (calm and frameless styles).
static func attach(panel: Control, edge: Color, radius: float, shown := true) -> void:
	var first := not panel.has_meta(META)
	panel.set_meta(
		META,
		{"color": Color(edge.lerp(NeonPalette.UI_TEXT, 0.7), 1.0), "radius": radius, "shown": shown}
	)
	if first:
		panel.draw.connect(func() -> void: _on_draw(panel))
	panel.queue_redraw()


static func _on_draw(panel: Control) -> void:
	var m: Dictionary = panel.get_meta(META)
	if m.shown:
		paint(panel, m.color, m.radius)


## A soft wide halo first, then the bright thin line on top.
static func paint(on: Control, color: Color, radius: float) -> void:
	_paint(on, Color(color, 0.3), radius, 3.0)
	_paint(on, color, radius, 1.2)


static func _paint(on: Control, color: Color, radius: float, width: float) -> void:
	var size := on.size
	var r := minf(radius, minf(size.x, size.y) * 0.5)
	var o := Vector2(0.5, 0.5)
	_corner(on, color, width, o + Vector2(r, r), r, PI, Vector2.RIGHT, Vector2.DOWN, o)
	var br := size - o
	_corner(on, color, width, br - Vector2(r, r), r, 0.0, Vector2.LEFT, Vector2.UP, br)


## Bright arc around [param center], then two fading lines away from its ends.
static func _corner(
	on: Control,
	color: Color,
	width: float,
	center: Vector2,
	r: float,
	from: float,
	ax: Vector2,
	ay: Vector2,
	edge: Vector2
) -> void:
	on.draw_arc(center, r, from, from + PI * 0.5, 8, color, width, true)
	_fade(on, color, width, Vector2(center.x, edge.y), ax * (on.size.x - 2.0 * r) * REACH)
	_fade(on, color, width, Vector2(edge.x, center.y), ay * (on.size.y - 2.0 * r) * REACH)


static func _fade(on: Control, color: Color, width: float, start: Vector2, run: Vector2) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		points.append(start + run * t)
		colors.append(Color(color, color.a * (1.0 - t)))
	on.draw_polyline_colors(points, colors, width, true)
