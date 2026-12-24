class_name AreaView
extends Node3D
## Editor display of zones, special places and further player starts: outlines and a faint
## fill per zone kind, posts for point places, outlines for area places with the parking
## direction, a draft line for the area being drawn and markers for all starts. Lines are drawn
## over the terrain; nothing of this shows while playing.

const LIFT := 0.7
const FILL_ALPHA := 0.16
const ZONE_COLORS := {
	"wohnen": NeonPalette.NEON_GREEN,
	"gewerbe": NeonPalette.NEON_CYAN,
	"industrie": NeonPalette.NEON_ORANGE,
	"park": NeonPalette.MEADOW,
	"altstadt": NeonPalette.NEON_YELLOW,
	"hafen": NeonPalette.WATER_SPARK,
	"frei": NeonPalette.MOON,
}
const PLACE_COLORS := {
	"mission": NeonPalette.NEON_PINK,
	"laden": NeonPalette.NEON_YELLOW,
	"parkplatz": NeonPalette.NEON_CYAN,
	"tankstelle": NeonPalette.NEON_ORANGE,
	"sperrzone": NeonPalette.NEON_PINK,
	"aussicht": NeonPalette.NEON_VIOLET,
	"liegeplatz": NeonPalette.WATER_SPARK,
}

## Ground height at (x, z); flat without terrain.
var ground: Callable
var _lines := ImmediateMesh.new()
var _fill := ImmediateMesh.new()
var _draft := ImmediateMesh.new()


func _ready() -> void:
	name = "FlaechenAnsicht"
	for m: ImmediateMesh in [_fill, _lines, _draft]:
		var inst := MeshInstance3D.new()
		inst.mesh = m
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.material_override = _material(m == _fill)
		add_child(inst)


static func _material(fill: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = not fill
	mat.render_priority = 9 if fill else 10
	if fill:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## Redraws everything of [param map]; [param sel] = {kind: "zone"/"place"/"start", index}.
func refresh(map: MapData, sel: Dictionary = {}) -> void:
	_lines.clear_surfaces()
	_fill.clear_surfaces()
	if map == null:
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	_fill.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in map.zones.size():
		var z: Dictionary = map.zones[i]
		var c: Color = ZONE_COLORS.get(str(z.get("art", "")), NeonPalette.MOON)
		var lit: bool = sel.get("kind") == "zone" and int(sel.get("index", -1)) == i
		_area(MapZones.polygon(z), c, lit, true)
	for i: int in map.places.size():
		var lit: bool = sel.get("kind") == "place" and int(sel.get("index", -1)) == i
		_place(map.places[i], lit)
	var starts := MapStarts.all(map)
	for i: int in starts.size():
		var lit: bool = sel.get("kind") == "start" and int(sel.get("index", -1)) == i
		_start(starts[i], lit)
	_lines.surface_add_vertex(Vector3.ZERO)  # a surface needs at least one vertex pair
	_lines.surface_add_vertex(Vector3.ZERO)
	_lines.surface_end()
	_fill.surface_add_vertex(Vector3.ZERO)
	_fill.surface_add_vertex(Vector3.ZERO)
	_fill.surface_add_vertex(Vector3.ZERO)
	_fill.surface_end()


## The line being drawn ([param pts]) plus the rubber band to [param cursor].
func show_draft(pts: PackedVector2Array, cursor: Vector2, color: Color) -> void:
	_draft.clear_surfaces()
	if pts.is_empty():
		return
	_draft.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p: Vector2 in pts:
		_vertex(_draft, p, color)
	_vertex(_draft, cursor, Color(color, 0.5))
	_draft.surface_end()


func clear_draft() -> void:
	_draft.clear_surfaces()


func _area(poly: PackedVector2Array, c: Color, lit: bool, filled: bool) -> void:
	if poly.size() < 3:
		return
	var line := NeonPalette.MOON if lit else c
	for i: int in poly.size():
		_seg(poly[i], poly[(i + 1) % poly.size()], line)
		if lit:
			_cross(poly[i], 1.5, NeonPalette.MOON)
	if not filled:
		return
	var tri := Geometry2D.triangulate_polygon(poly)
	var fc := Color(c, FILL_ALPHA * (2.0 if lit else 1.0))
	for k: int in tri:
		_vertex(_fill, poly[k], fc)


func _place(p: Dictionary, lit: bool) -> void:
	var kind := str(p.get("art", ""))
	var c: Color = PLACE_COLORS.get(kind, NeonPalette.MOON)
	if not p.has("punkte"):
		_post(MapPlaces.spot(p), c if not lit else NeonPalette.MOON, 8.0)
		if p.has("richtung"):
			_arrow(MapPlaces.spot(p), float(p["richtung"]), c)
		return
	var poly := MapZones.polygon(p)
	_area(poly, c, lit, kind == MapPlaces.BLOCKED)
	if kind == MapPlaces.BLOCKED:
		for i: int in range(0, poly.size() - 2, 2):
			_seg(poly[i], poly[i + 2], c)  # hatching marks the no-go area
	if p.has("richtung"):
		_arrow(MapZones.centre(poly), float(p["richtung"]), c)


func _arrow(at: Vector2, degrees: float, c: Color) -> void:
	var d := Vector2.from_angle(deg_to_rad(90.0 - degrees))
	_seg(at, at + d * 6.0, c)
	_seg(at + d * 6.0, at + d * 4.0 + d.orthogonal() * 1.5, c)


func _start(s: Dictionary, lit: bool) -> void:
	var at := Vector2(float(s["x"]), float(s["z"]))
	var c := NeonPalette.NEON_GREEN if bool(s["haupt"]) else NeonPalette.NEON_CYAN
	if lit:
		c = NeonPalette.MOON
	_post(at, c, 6.0)
	var d := Vector2.from_angle(deg_to_rad(90.0 - float(s["rot"])))
	_seg(at, at + d * 5.0, c)


func _post(p: Vector2, c: Color, h: float) -> void:
	var y := _y(p)
	_lines.surface_set_color(c)
	_lines.surface_add_vertex(Vector3(p.x, y, p.y))
	_lines.surface_add_vertex(Vector3(p.x, y + h, p.y))
	_cross(p, 2.0, c)


func _cross(p: Vector2, s: float, c: Color) -> void:
	_seg(p - Vector2(s, 0.0), p + Vector2(s, 0.0), c)
	_seg(p - Vector2(0.0, s), p + Vector2(0.0, s), c)


func _seg(a: Vector2, b: Vector2, c: Color) -> void:
	_vertex(_lines, a, c)
	_vertex(_lines, b, c)


func _vertex(m: ImmediateMesh, p: Vector2, c: Color) -> void:
	m.surface_set_color(c)
	m.surface_add_vertex(Vector3(p.x, _y(p), p.y))


func _y(p: Vector2) -> float:
	return (float(ground.call(p)) if ground.is_valid() else 0.0) + LIFT
