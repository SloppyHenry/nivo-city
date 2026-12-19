class_name Minimap
extends PanelContainer
## Minimap bottom left (docs/concepts/HUD.md): a rounded square in a glass frame with "N"
## above it and zoom buttons (+/−) beside it, always on for orientation: every street
## and path around the player, heading up; with a route also
## the navigation route in cyan, the goal as a dot at the edge when it is far away, and the
## next turn-by-turn step ([method MobilNet.next_step]) as an arrow with metres at the top.
## Display only: roads come from [method MobilNet.plan], the route from [member ClientState.navi].

## In pixels of the 640×360 base viewport (the window shows it scaled): the map itself.
const SIZE := Vector2(88.0, 78.0)
const MARGIN := 10.0
const ZOOM_BUTTON := 13.0
## Room above the map for "N".
const NORTH_ROOM := 8.0
## Height of the whole block from the bottom screen edge (the chat sits above).
const TOP_FROM_BOTTOM := MARGIN + SIZE.y + NORTH_ROOM + 8.0
const MIN_RANGE_M := 90.0
const MAX_RANGE_M := 880.0
const FONT_SIZE := 8
## Metres from the centre to the edge of the map at the start.
const RANGE_M := 220.0
const ROUTE_COLOR := NeonPalette.NEON_CYAN
const ROAD_COLOR := NeonPalette.UI_TEXT_DIM
const GOAL_COLOR := NeonPalette.NEON_PINK
const PLAYER_COLOR := NeonPalette.UI_TEXT
## Least time between two lookups of the next step while moving (ms).
const STEP_MS := 250
## Arrow per step kind ([code]route.rs[/code]).
const STEP_SIGNS := {
	"links": "←",
	"rechts": "→",
	"leicht_links": "↖",
	"leicht_rechts": "↗",
	"scharf_links": "↙",
	"scharf_rechts": "↘",
	"wenden": "↶",
	"ziel": "◎",
}

## Each road: PackedVector2Array of world xz points; the main classes are drawn wider.
var roads: Array[PackedVector2Array] = []
var road_wide: Array[bool] = []
## Lanes and foot, gravel and forest paths: drawn thin and faint, for orientation only.
var road_path: Array[bool] = []
## Bounding box per road, so far roads are skipped without projecting their points.
var road_box: Array[Rect2] = []
var route := PackedVector2Array()
var goal := Vector2.INF
## The own apartment ([HomeMarker]), INF without one.
var home := Vector2.INF
var center := Vector2.ZERO
var yaw := 0.0
## The next step {art, x, z, bei_m, in_m}, {} without one.
var step: Dictionary = {}
var _navi: Dictionary = {}
var _step_at := -1000000
## Metres from the centre to the edge of the map (+/− change it).
var range_m := RANGE_M
var _canvas := Control.new()
var _map := PanelContainer.new()
var _step_text := ""
var _style := -1


func _init() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = MARGIN
	offset_right = MARGIN
	offset_top = -MARGIN
	offset_bottom = -MARGIN
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	var north := HudParts.label(NeonPalette.UI_TEXT, FONT_SIZE, true, true)
	north.text = "N"
	north.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	north.custom_minimum_size.y = NORTH_ROOM
	column.add_child(north)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.custom_minimum_size = SIZE
	# The rounded panel masks the drawing.
	_map.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	_map.add_child(_canvas)
	column.add_child(_map)
	row.add_child(column)
	var zoom := VBoxContainer.new()
	zoom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom.alignment = BoxContainer.ALIGNMENT_END
	zoom.add_theme_constant_override("separation", 3)
	for step_by: float in [1.0 / 1.5, 1.5]:
		var b := Button.new()
		b.name = "ZoomIn" if step_by < 1.0 else "ZoomOut"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(ZOOM_BUTTON, ZOOM_BUTTON)
		b.pressed.connect(zoom_by.bind(step_by))
		zoom.add_child(b)
	row.add_child(zoom)
	add_child(row)
	visible = false


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	use_style(Settings.data.display.hud_style)


## Draws the frames in [param style] ([enum SettingsOptions.HudStyle]).
func use_style(style: int) -> void:
	if style == _style:
		return
	_style = style
	var look := HudLook.of(style)
	var plain := not look.framed
	add_theme_stylebox_override(
		"panel",
		StyleBoxEmpty.new() if plain else HudParts.glass_box(look, look.profile, 7, Vector2(5, 3))
	)
	HudSheen.attach(self, look.profile, 7, look.glow > 0)
	var inner := HudParts.glass_box(look, Color(look.goals, 0.5), 5, Vector2.ZERO)
	inner.bg_color = Color(NeonPalette.SIGN_PANEL, 0.6 if plain else 0.9)
	inner.shadow_size = 0
	_map.add_theme_stylebox_override("panel", inner)
	var idle_box := HudParts.glass_box(look, look.tile, 4, Vector2.ZERO)
	var hover_box := HudParts.glass_box(look, NeonPalette.NEON_CYAN, 4, Vector2.ZERO)
	var active_box := HudParts.glass_box(look, look.active, 4, Vector2.ZERO)
	for b: Button in find_children("Zoom*", "Button", true, false):
		b.tooltip_text = "Reinzoomen" if b.name == "ZoomIn" else "Rauszoomen"
		b.add_theme_stylebox_override("normal", idle_box)
		b.add_theme_stylebox_override("hover", hover_box)
		b.add_theme_stylebox_override("pressed", active_box)
		b.add_theme_stylebox_override("focus", hover_box)
		for old: Node in b.get_children():
			old.free()
		var icon := HudParts.icon(&"plus" if b.name == "ZoomIn" else &"minus", look.text, 7.0)
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.add_child(icon)


## Zooms in (factor < 1) or out; the range stays within [MIN_RANGE_M, MAX_RANGE_M].
func zoom_by(factor: float) -> void:
	range_m = clampf(range_m * factor, MIN_RANGE_M, MAX_RANGE_M)
	_canvas.queue_redraw()


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		use_style(Settings.data.display.hud_style)


## Reads the roads of [param plan] ({strassen: [{k, p: [[x, z], …]}]}).
func set_plan(plan: Dictionary) -> void:
	roads.clear()
	road_wide.clear()
	road_path.clear()
	road_box.clear()
	for s: Variant in plan.get("strassen", []):
		if not s is Dictionary:
			continue
		var line := points(s.get("p", []))
		roads.append(line)
		var box := Rect2(line[0], Vector2.ZERO) if not line.is_empty() else Rect2()
		for q: Vector2 in line:
			box = box.expand(q)
		road_box.append(box)
		var k := int(s.get("k", 99))
		road_wide.append(k <= StreetGraph.Class.COLLECTOR)
		road_path.append(k >= StreetGraph.Class.LANE and k <= StreetGraph.Class.FOREST)
	visible = not roads.is_empty()
	_canvas.queue_redraw()


## Player position and heading ([signal PlayerModeSwitch.pose_changed]).
func show_pose(pos: Vector2, heading: float, _mode: int) -> void:
	if pos.distance_to(center) < 0.5 and absf(heading - yaw) < 0.01:
		return
	center = pos
	yaw = heading
	# The step lookup crosses into Rust with the whole route: a few times a second is enough.
	var now := Time.get_ticks_msec()
	if now - _step_at >= STEP_MS:
		_step_at = now
		_update_step()
	_canvas.queue_redraw()


## The route of [param state] ({} hides it).
func show_state(state: ClientState) -> void:
	_navi = state.navi
	home = HomeMarker.of(state.life)
	route = points(state.navi.get("punkte", []))
	var g: Dictionary = state.navi.get("ziel", {})
	goal = Vector2(float(g["x"]), float(g["z"])) if g.has("x") and g.has("z") else Vector2.INF
	if route.size() < 2:
		route = PackedVector2Array()
		goal = Vector2.INF
		_navi = {}
	_update_step()
	_canvas.queue_redraw()


## The route as received ({} without one).
func navi() -> Dictionary:
	return _navi


func _update_step() -> void:
	step = {} if _navi.is_empty() else MobilNet.next_step(_navi, center)
	_step_text = step_text(step)


## "→ 120 m" for [param s], "" without a step.
static func step_text(s: Dictionary) -> String:
	if s.is_empty():
		return ""
	var sign := str(STEP_SIGNS.get(str(s.get("art", "")), "↑"))
	var m := int(s.get("in_m", 0))
	var dist := "%d m" % (int(round(m / 10.0)) * 10) if m < 1000 else "%.1f km" % (m / 1000.0)
	return "%s %s" % [sign, dist]


## [[x, z], …] → PackedVector2Array.
static func points(list: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if list is Array:
		for p: Variant in list:
			if p is Array and p.size() >= 2:
				out.append(Vector2(float(p[0]), float(p[1])))
	return out


## World xz [param p] in map pixels relative to the centre: heading points up, [param scale]
## pixels per metre. Forward is (sin yaw, cos yaw) as in [AvatarController].
static func to_map(p: Vector2, from: Vector2, heading: float, scale: float) -> Vector2:
	var d := p - from
	var ahead := Vector2(sin(heading), cos(heading))
	var right := Vector2(-ahead.y, ahead.x)
	return Vector2(d.dot(right), -d.dot(ahead)) * scale


## [param at] pulled onto the circle of [param radius] if it lies outside.
static func on_edge(at: Vector2, radius: float) -> Vector2:
	return at if at.length() <= radius else at.normalized() * radius


func _paint() -> void:
	var mid := SIZE * 0.5
	var r := minf(mid.x, mid.y)
	draw_map(_canvas, mid, r / range_m, center, yaw, r - 5.0)
	# The next step at the top, above the player arrow.
	text_at(_canvas, _step_text, Vector2(0, 11), SIZE.x, ROUTE_COLOR)


## [param text] centred in [param width] at [param at] (baseline) in the HUD font.
static func text_at(
	canvas: CanvasItem, text: String, at: Vector2, width: float, color: Color
) -> void:
	if text.is_empty():
		return
	var font: Font = UiFonts.mono()
	if font == null:
		font = ThemeDB.fallback_font
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, FONT_SIZE, color)


## Draws roads, route, next turn, goal and the player onto [param canvas]: world point
## [param view] at [param mid], [param heading] up, [param scale] pixels per metre. The goal
## is kept within [param edge] pixels of the middle. Also used by [NaviMap].
func draw_map(
	canvas: CanvasItem, mid: Vector2, scale: float, view: Vector2, heading: float, edge: float
) -> void:
	var reach := edge / scale * 1.5
	var seen := Rect2(view - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
	for i: int in roads.size():
		if not seen.intersects(road_box[i], true):
			continue
		var line := _project(roads[i], mid, scale, view, heading, INF)
		if line.size() >= 2:
			if road_path[i]:
				canvas.draw_polyline(line, Color(ROAD_COLOR, 0.45), 1.0, true)
			else:
				canvas.draw_polyline(line, ROAD_COLOR, 3.0 if road_wide[i] else 1.5, true)
	var way := _project(route, mid, scale, view, heading, INF)
	if way.size() >= 2:
		canvas.draw_polyline(way, ROUTE_COLOR, 3.5, true)
	if step.has("x") and str(step.get("art", "")) != "ziel":
		var at := Vector2(float(step["x"]), float(step["z"]))
		canvas.draw_circle(mid + to_map(at, view, heading, scale), 4.0, ROUTE_COLOR)
	if home != Vector2.INF:
		HomeMarker.draw(canvas, mid + on_edge(to_map(home, view, heading, scale), edge))
	if goal != Vector2.INF:
		var g := on_edge(to_map(goal, view, heading, scale), edge)
		canvas.draw_circle(mid + g, 5.0, GOAL_COLOR)
	# The player: an arrow in the direction of travel.
	var me := mid + to_map(center, view, heading, scale)
	var ahead := to_map(center + Vector2(sin(yaw), cos(yaw)), center, heading, 1.0)
	var tip := PackedVector2Array([Vector2(0, -8), Vector2(6, 6), Vector2(-6, 6)])
	for i: int in tip.size():
		tip[i] = me + tip[i].rotated(ahead.angle() + PI / 2.0)
	canvas.draw_colored_polygon(tip, PLAYER_COLOR)


func _project(
	line: PackedVector2Array,
	mid: Vector2,
	scale: float,
	view: Vector2,
	heading: float,
	reach: float,
) -> PackedVector2Array:
	var out := PackedVector2Array()
	var near := false
	for p: Vector2 in line:
		near = near or p.distance_to(view) < reach
		out.append(mid + to_map(p, view, heading, scale))
	return out if near else PackedVector2Array()


## Inverse of [method to_map]: map pixels relative to the centre back to world xz.
static func from_map(px: Vector2, from: Vector2, heading: float, scale: float) -> Vector2:
	var ahead := Vector2(sin(heading), cos(heading))
	var right := Vector2(-ahead.y, ahead.x)
	return from + right * (px.x / scale) - ahead * (px.y / scale)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_canvas.size = SIZE
