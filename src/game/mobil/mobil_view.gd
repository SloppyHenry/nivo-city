class_name MobilView
extends Node3D
## Shows what belongs to the electric car in the world (docs/concepts/PHASE4_MOBIL.md): the
## charging stations as neon pillars and the navigation route as a glowing band on the road.
## Display only: stations come from [MobilNet], the route from the server ([ClientState.navi]).

## Pillar size in m.
const PILLAR := Vector3(0.7, 2.2, 0.45)
## Height of the route band above the road and its width in m.
const BAND_LIFT := 0.12
const BAND_WIDTH := 1.6
## Route points are filled in this often (m), so the band follows the road surface.
const BAND_STEP := 4.0
const STATION_COLOR := NeonPalette.NEON_CYAN
const ROUTE_COLOR := NeonPalette.NEON_PINK

var net: MobilNet = null
var stations: Array = []
var _route_mesh: MeshInstance3D = null
var _route_key := ""
## Pillars whose road is still being built ([method _process]).
var _waiting: Array[MeshInstance3D] = []


## Places the stations of [param graph].
func build(
	graph: StreetGraph, buildings: Array[GlbPlacement] = [], plan: StreetPlanData = null
) -> void:
	net = MobilNet.of(graph, buildings, plan)
	stations = [] if net == null else net.stations()
	for s: Variant in stations:
		if s is Dictionary:
			_add_station(s)
	_route_mesh = MeshInstance3D.new()
	_route_mesh.name = "Route"
	_route_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_route_mesh.material_override = _glow(ROUTE_COLOR, 0.55)
	_route_mesh.visible = Settings.data.display.show_route_band
	add_child(_route_mesh)
	Settings.changed.connect(_on_settings)


## Shows the route of [param state] (none: hidden).
func show_state(state: ClientState) -> void:
	var points: Array = state.navi.get("punkte", [])
	var key := str(points.size()) + str(state.navi.get("meter", 0))
	if key == _route_key or _route_mesh == null:
		return
	_route_key = key
	_route_mesh.mesh = band(points, _road()) if points.size() >= 2 else null


## The line on the road can be switched off in the settings (display).
func _on_settings(_section: StringName) -> void:
	if _route_mesh != null:
		_route_mesh.visible = Settings.data.display.show_route_band


## A flat band along [param points] ([x, z] pairs) at the road height of [param road].
static func band(points: Array, road: RoadHeight) -> ArrayMesh:
	var line := _dense(points)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := 0.0
	for i: int in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var side := (b - a).normalized().orthogonal() * BAND_WIDTH * 0.5
		var ya := _height(road, a, last)
		var yb := _height(road, b, ya)
		last = yb
		var a1 := Vector3(a.x + side.x, ya, a.y + side.y)
		var a2 := Vector3(a.x - side.x, ya, a.y - side.y)
		var b1 := Vector3(b.x + side.x, yb, b.y + side.y)
		var b2 := Vector3(b.x - side.x, yb, b.y - side.y)
		for v: Vector3 in [a1, b1, a2, a2, b1, b2]:
			st.add_vertex(v)
	return st.commit()


static func _dense(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in points.size():
		var p := Vector2(float(points[i][0]), float(points[i][1]))
		if i > 0:
			var from := out[out.size() - 1]
			var steps := int(from.distance_to(p) / BAND_STEP)
			for k: int in range(1, steps):
				out.append(from.lerp(p, float(k) / steps))
		out.append(p)
	return out


static func _height(road: RoadHeight, p: Vector2, near: float) -> float:
	var y := NAN if road == null else road.height_at(p.x, p.y, near if near != 0.0 else INF)
	return (near if is_nan(y) else y) + BAND_LIFT


func _add_station(s: Dictionary) -> void:
	var at := Vector2(float(s["x"]), float(s["z"]))
	var pillar := MeshInstance3D.new()
	pillar.name = "Saeule_%s" % s["id"]
	var box := BoxMesh.new()
	box.size = PILLAR
	pillar.mesh = box
	pillar.material_override = _glow(STATION_COLOR, 1.0)
	pillar.position = Vector3(at.x, PILLAR.y * 0.5, at.y)
	pillar.rotation.y = float(s.get("yaw", 0.0))
	var label := Label3D.new()
	label.text = "⚡ %s" % s["name"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = STATION_COLOR
	label.font_size = 48
	label.pixel_size = 0.01
	label.position = Vector3(0.0, PILLAR.y * 0.5 + 0.6, 0.0)
	pillar.add_child(label)
	add_child(pillar)
	_waiting.append(pillar)


## Stands the pillars on the road once it lies on its terrain (behind the loading screen).
func _process(_delta: float) -> void:
	if WorldLoadScreen.is_active() and not WorldLoadScreen.current.world_ready:
		return
	set_process(false)
	var road := _road()
	for pillar: MeshInstance3D in _waiting:
		var y := NAN if road == null else road.height_at(pillar.position.x, pillar.position.z)
		pillar.position.y = (0.0 if is_nan(y) else y) + PILLAR.y * 0.5
	_waiting.clear()


static func _glow(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color, alpha)
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	return mat


func _road() -> RoadHeight:
	var parent := get_parent()
	var life := null if parent == null else parent.get_node_or_null("CityLife") as CityLife
	return null if life == null else life.road
