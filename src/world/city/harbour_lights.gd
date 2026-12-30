class_name HarbourLights
extends Node3D
## The harbour at night: lit cabins, neon tubes and a chain of lights on the ships, a few lamps
## at the terminal and a white line along the edge of the turning circles. Picture only; the
## street lamps of the harbour are [HarbourLamps].

const NAME := "Hafenlicht"
const SHIP := "fahrzeuge/ship_"
const CLUB := "fahrzeuge/ship_cruise_club"
const CAR_FERRY := "fahrzeuge/ship_car_ferry"
const SMALL_FERRY := "fahrzeuge/ship_passenger_ferry"
const GLOW: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Name part of the dark panes on the ships; how many of ten are lit, their brightness.
const PANE := "vx_glas_2f4452"
## The cabin windows of the cruise ship are painted; above this height (m) the paint is a window.
const CABIN := "vx_3a5673"
const CABIN_FROM := 9.5
## Cabins are lit as a whole: their size along the ship and in height.
const CABIN_SIZE := Vector2(2.0, 3.0)
const LIT := 8
const PANE_ENERGY := 1.1
const PANE_OUT := 0.04
const NEON_ENERGY := 1.9
const FAR := 900.0
## Lights hang between these points (ship's space), a bulb every [constant BULB_EVERY] m.
const CHAINS: Dictionary[String, Array] = {
	CLUB: [Vector3(0, 9.4, -43), Vector3(0, 28.6, -11.5), Vector3(0, 27, 28), Vector3(0, 11, 43)],
	CAR_FERRY: [Vector3(0, 9.8, -8), Vector3(0, 14.8, 0), Vector3(0, 11.6, 12)],
	SMALL_FERRY: [Vector3(0, 4.3, -16), Vector3(0, 11.1, -4), Vector3(0, 7.1, 12)],
}
const BULB_COLORS: Array[Color] = [
	NeonPalette.WINDOW_WARM, NeonPalette.NEON_PINK, NeonPalette.WINDOW_WARM, NeonPalette.NEON_CYAN
]
const BULB := 0.26
const BULB_EVERY := 1.3
const SAG := 0.05
## Neon tubes: start, end (model space) and colour, on both sides (x and -x).
const TUBES: Dictionary[String, Array] = {
	CLUB:
	[
		[Vector3(9.1, 10.0, -6), Vector3(9.1, 10.0, 13), NeonPalette.NEON_CYAN],
		[Vector3(8.75, 10.0, 14), Vector3(8.75, 10.0, 36), NeonPalette.NEON_CYAN],
		[Vector3(9.1, 18.5, -6), Vector3(9.1, 18.5, 13), NeonPalette.NEON_PINK],
		[Vector3(8.75, 18.5, 14), Vector3(8.75, 18.5, 36), NeonPalette.NEON_PINK],
	],
	CAR_FERRY: [[Vector3(6.2, 4.7, -8), Vector3(6.2, 4.7, 10), NeonPalette.NEON_ORANGE]],
	SMALL_FERRY: [[Vector3(3.65, 3.85, -8), Vector3(3.65, 3.85, 8), NeonPalette.NEON_CYAN]],
}
const TUBE := 0.12
## Real lamps: place, reach (m), colour.
const LAMPS: Dictionary[String, Array] = {
	CLUB:
	[
		[Vector3(13, 9, -14), 20.0, NeonPalette.WINDOW_WARM],
		[Vector3(-13, 9, -14), 20.0, NeonPalette.WINDOW_WARM],
		[Vector3(13, 9, 16), 20.0, NeonPalette.NEON_CYAN],
		[Vector3(-13, 9, 16), 20.0, NeonPalette.NEON_CYAN],
	],
	CAR_FERRY:
	[
		[Vector3(15, 7, -7), 17.0, NeonPalette.WINDOW_WARM],
		[Vector3(-15, 7, 7), 17.0, NeonPalette.WINDOW_WARM],
	],
	HarbourModels.CRUISE:
	[
		[Vector3(-19, 6.8, 23), 22.0, NeonPalette.LAMP_WARM],
		[Vector3(19, 6.8, 23), 22.0, NeonPalette.LAMP_WARM],
	],
}
## White line at a turning circle: distance from the edge and width (m).
const LINE := Vector2(0.4, 0.15)
const LINE_STEP := deg_to_rad(5.0)

static var _panes: Dictionary[String, ArrayMesh] = {}


## Shows everything anew for [param life]; not on the server.
static func refresh(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server:
		return
	var all := HarbourLights.new()
	all.name = NAME
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if key.begins_with(SHIP):
			all._show(panes(key), p.transform, PANE_ENERGY)
		all._neon(key, p.transform)
		for lamp: Array in LAMPS.get(key, []):
			all._lamp(p.transform * (lamp[0] as Vector3), lamp[1], lamp[2])
	all._lines(HarbourLamps.circles(life.solid_source[0], life.solid_source[1], placed))
	if all.get_child_count() > 0:
		life.add_child(all)
	else:
		all.free()


## Lit panes of the ship [param key], just in front of its dark ones.
static func panes(key: String) -> ArrayMesh:
	if _panes.has(key):
		return _panes[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if String(part.name).ends_with(StreetLampAssets.FERN_SUFFIX):
			continue
		for s: int in part.mesh.get_surface_count():
			var mat := part.mesh.surface_get_material(s)
			var label := "" if mat == null else mat.resource_name
			var cabin := key == CLUB and label.contains(CABIN)
			if label.contains(PANE) or cabin:
				var xf := GlbFlattener._relative(part, root)
				_add_panes(tool, part.mesh.surface_get_arrays(s), xf, cabin)
	root.free()
	_panes[key] = tool.commit()
	return _panes[key]


static func _add_panes(tool: SurfaceTool, arrays: Array, xf: Transform3D, cabin: bool) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t: int in range(0, idx.size(), 3):
		var at := xf * verts[idx[t]]
		var pane := Vector2i(t / 6, roundi(xf.origin.z * 10.0))  # two triangles each
		if cabin:
			var mid := (at + xf * verts[idx[t + 1]] + xf * verts[idx[t + 2]]) / 3.0
			pane = Vector2i((Vector2(mid.z, mid.y) / CABIN_SIZE).floor())
			if mid.y < CABIN_FROM:
				continue
		var dice := hash(pane)
		if dice % 10 >= LIT or absf((xf.basis * normals[idx[t]]).y) > 0.5:
			continue
		tool.set_color(NeonPalette.WINDOW_HOME[dice / 10 % NeonPalette.WINDOW_HOME.size()])
		for k: int in 3:
			tool.add_vertex(xf * (verts[idx[t + k]] + normals[idx[t + k]] * PANE_OUT))


## Chain of lights and neon tubes of [param key].
func _neon(key: String, at: Transform3D) -> void:
	var xfs: Array[Transform3D] = []
	var colors: Array[Color] = []
	for bulb: Vector3 in bulbs(CHAINS.get(key, [])):
		xfs.append(at * Transform3D(Basis.from_scale(Vector3.ONE * BULB), bulb))
		colors.append(BULB_COLORS[colors.size() % BULB_COLORS.size()])
	for tube: Array in TUBES.get(key, []):
		for side: float in [-1.0, 1.0]:
			var flip := Vector3(side, 1.0, 1.0)
			var a: Vector3 = tube[0] * flip
			var b: Vector3 = tube[1] * flip
			var box := Basis.from_scale(Vector3(TUBE, TUBE, a.distance_to(b)))
			xfs.append(at * Transform3D(box, (a + b) * 0.5))
			colors.append(tube[2])
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	_place(node, NEON_ENERGY)


## The bulbs along [param line], sagging between its points.
static func bulbs(line: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in line.size() - 1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var n := maxi(1, roundi(a.distance_to(b) / BULB_EVERY))
		for k: int in n:
			var t := float(k) / n
			var drop := 4.0 * t * (1.0 - t) * SAG * a.distance_to(b)
			out.append(a.lerp(b, t) + Vector3.DOWN * drop)
	return out


func _show(mesh: Mesh, at: Transform3D, energy: float) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	_place(node, energy)


func _place(node: GeometryInstance3D, energy: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW
	mat.set_shader_parameter(&"energy", energy)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = FAR
	add_child(node)


## White line along the edge of the turning circles [param list], open toward the street.
func _lines(list: Array[Array]) -> void:
	if list.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := Vector3.UP * (StreetMesher.Y_OFFSET + StreetMarkings.LINE_LIFT)
	for c: Array in list:
		var fillet := StreetNodeShape.CUL_FILLET
		var gap := asin((StreetGraph.road_half(c[2]) + fillet) / (StreetRules.CUL_RADIUS + fillet))
		var start := atan2(c[1].x, c[1].z) + gap
		var n := ceili((TAU - 2.0 * gap) / LINE_STEP)
		var step := (TAU - 2.0 * gap) / n
		for k: int in n:
			var ring: Array[Vector3] = []
			for a: float in [start + k * step, start + (k + 1) * step]:
				for r: float in [LINE.x, LINE.x + LINE.y]:
					var out := Vector3(sin(a), 0.0, cos(a)) * (StreetRules.CUL_RADIUS - r)
					ring.append(c[0] + lift + out)
			for i: int in [0, 1, 2, 1, 3, 2]:
				tool.set_normal(Vector3.UP)
				tool.add_vertex(ring[i])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.MARKING_WHITE
	mat.emission_enabled = true
	mat.emission = NeonPalette.MARKING_WHITE
	mat.emission_energy_multiplier = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _lamp(at: Vector3, reach: float, color: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_color = color.lerp(NeonPalette.UI_TEXT, 0.25)
	lamp.light_energy = 2.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 110.0
	lamp.distance_fade_length = 30.0
	add_child(lamp)
