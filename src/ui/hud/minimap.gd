class_name Minimap
extends PanelContainer
## Minimap bottom left (docs/concepts/HUD.md), heading up, in a round [MinimapFrame]: the city
## around the player ([MinimapGround]), the route in pink, the goal at the edge and the next step
## ([method MobilNet.next_step]) as an arrow with metres at the top. Display only: the city comes
## from [CityMapData], the route from [member ClientState.navi].

## In pixels of the 640×360 base viewport (the window shows it scaled): the map itself.
const SIZE := Vector2(90.0, 90.0)
const MARGIN := 10.0
## Height of the whole block from the bottom screen edge (the chat sits above).
const TOP_FROM_BOTTOM := MARGIN + SIZE.y + MinimapFrame.RIM * 2.0 + 6.0
const MIN_RANGE_M := 90.0
const MAX_RANGE_M := 880.0
const FONT_SIZE := 8
## Metres from the centre to the edge of the map at the start.
const RANGE_M := 220.0
const ROUTE_COLOR := MapPalette.ROUTE
const ERRAND_COLOR := NeonPalette.NEON_ORANGE
## Size of the badges of places.
const PIN_RADIUS := 4.4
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

## The city as every map draws it; null without one.
var city: CityMapData = null
var route := PackedVector2Array():
	set(value):
		route = value
		_ground.show_route(value)
var goal := Vector2.INF
var home := Vector2.INF  ## The own apartment ([HomeMarker]), INF without one.
## Where a small job from the street leads ([ResidentTalk]), INF without one.
var errand := Vector2.INF
var center := Vector2.ZERO
var yaw := 0.0
## The next step {art, x, z, bei_m, in_m}, {} without one.
var step: Dictionary = {}
var _navi: Dictionary = {}
var _step_at := -1000000
## Metres from the centre to the edge of the map (+/− change it).
var range_m := RANGE_M
var _canvas := Control.new()
var _ground := MinimapGround.new()
var _frame := MinimapFrame.new(_canvas)
var _step_text := ""
var _step_box := CityMapBoard.panel(ROUTE_COLOR)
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
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_canvas.draw.connect(_paint)
	_canvas.add_child(_ground)
	_canvas.add_child(_ground.pins)
	_frame.zoomed.connect(zoom_by)
	add_child(_frame)
	visible = false


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	use_style(Settings.data.display.hud_style)


## Draws the frames in [param style] ([enum SettingsOptions.HudStyle]).
func use_style(style: int) -> void:
	if style != _style:
		_style = style
		_frame.use_look(HudLook.of(style))


## Zooms in (factor < 1) or out; the range stays within [MIN_RANGE_M, MAX_RANGE_M].
func zoom_by(factor: float) -> void:
	range_m = clampf(range_m * factor, MIN_RANGE_M, MAX_RANGE_M)
	_canvas.queue_redraw()


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		use_style(Settings.data.display.hud_style)


## Shows [param data] here and on the maps that read from this one.
func set_city(data: CityMapData) -> void:
	city = data
	visible = data != null and not data.streets.is_empty()
	_ground.use(data)
	_canvas.queue_redraw()


## Marks more places on every map (shops come after the streets).
func add_places(list: Array[Dictionary]) -> void:
	if city != null:
		city.add_places(list)
		renew_places()


## The legend of the big map hid or showed a kind.
func renew_places() -> void:
	_ground.renew()
	_canvas.queue_redraw()


## Player position and heading ([signal PlayerModeSwitch.pose_changed]).
func show_pose(pos: Vector2, heading: float, _mode: int) -> void:
	if pos.distance_to(center) < 0.5 and absf(heading - yaw) < 0.01:
		return
	center = pos
	yaw = heading
	_frame.show_heading(yaw)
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
	var scale := r / range_m
	var frame := MinimapGround.placement(Vector2.ZERO, center, mid, yaw, scale)
	frame *= Transform2D(0.0, Vector2(scale, scale), 0.0, Vector2.ZERO)
	_ground.show_view(center, mid, yaw, scale, r, CityMapSurface.pixels(self))
	_ground.place_pins(frame, Rect2(Vector2.ZERO, SIZE).grow(PIN_RADIUS))
	_draw_marks(frame, mid, r - 7.0)
	if not _step_text.is_empty():
		var wide := MapMarks.width(_step_text, FONT_SIZE) + 10.0
		var box := Rect2(mid.x - wide * 0.5, 5.0, wide, 12.0)
		_canvas.draw_style_box(_step_box, box)
		text_at(_canvas, _step_text, Vector2(0, 14), SIZE.x, MapPalette.TEXT)


## Next turn, home, errand, goal and the player.
func _draw_marks(frame: Transform2D, mid: Vector2, edge: float) -> void:
	if step.has("x") and str(step.get("art", "")) != "ziel":
		var turn := frame * Vector2(float(step["x"]), float(step["z"]))
		_canvas.draw_circle(turn, 2.6, MapPalette.TEXT, true, -1.0, true)
	if home != Vector2.INF:
		HomeMarker.draw(_canvas, mid + on_edge(frame * home - mid, edge))
	if errand != Vector2.INF:
		var there := mid + on_edge(frame * errand - mid, edge)
		_canvas.draw_circle(there, 4.0, ERRAND_COLOR, true, -1.0, true)
	MapMarks.player(_canvas, mid, 0.0)
	if goal != Vector2.INF:
		var off := frame * goal - mid
		if off.length() <= edge:
			MapMarks.goal(_canvas, mid + off)
		else:
			_canvas.draw_circle(mid + on_edge(off, edge), 4.2, MapPalette.HALO, true, -1.0, true)
			_canvas.draw_circle(mid + on_edge(off, edge), 3.2, ROUTE_COLOR, true, -1.0, true)


## [param text] centred in [param width] at [param at] (baseline) in the HUD font.
static func text_at(
	canvas: CanvasItem, text: String, at: Vector2, width: float, color: Color
) -> void:
	if text.is_empty():
		return
	var font: Font = UiFonts.sans_medium()
	if font == null:
		font = ThemeDB.fallback_font
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, FONT_SIZE, color)


## Inverse of [method to_map]: map pixels relative to the centre back to world xz.
static func from_map(px: Vector2, from: Vector2, heading: float, scale: float) -> Vector2:
	var ahead := Vector2(sin(heading), cos(heading))
	var right := Vector2(-ahead.y, ahead.x)
	return from + right * (px.x / scale) - ahead * (px.y / scale)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_canvas.size = SIZE
