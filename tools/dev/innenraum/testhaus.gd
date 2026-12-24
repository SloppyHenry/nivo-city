extends RefCounted
## A small house with chairs round a table, a bed, a piano, an organ, a swimming basin with steps and a
## whirlpool, built in memory: checks seats (`plaetze_json`) and basins (`wasser_json`) before
## the first house brings them. [method put] hands it to the game like a GLB under
## [constant KEY], or in place of another house of the city; the door faces -z.

const KEY := "oeffentlich/testhaus"
const ENTRY := {
	"art": "dienst", "ganz": true, "tueren": [{"x": -5.0, "z": -6.0, "richtung": [0, -1]}]
}
const FURNITURE := "res://assets/models/innen/wohnungsmoebel/%s.glb"
## Top of the floor, rim of the basins (m).
const FLOOR := 0.25
const WALL := 3.4
const BASIN := Rect2(-0.5, -2.5, 7.0, 6.0)
const BASIN_BED := -1.5
const TUB := Vector2(-5.0, 3.6)
const TUB_R := 1.0
const TUB_BED := -0.55
const LEVEL := 0.1
const STEP_DEPTH := 0.35
const STEP_WIDTH := 1.6
## [piece, x, z, quarter turns]: at 0 the front looks to -z, at 1 to -x.
const PIECES: Array = [
	["esstisch_rund", -5.2, -1.2, 0],
	["stuhl_holz", -5.2, -0.45, 0],
	["stuhl_holz", -5.2, -1.95, 2],
	["stuhl_polster", -4.45, -1.2, 1],
	["stuhl_polster", -5.95, -1.2, 3],
	["bett_einzel", -2.4, 4.6, 0],
	["sofa_2sitzer_blau", 3.0, -4.6, 2],
]
## Piano, organ and lamps come from the list of the house (`einrichtung_json`): [piece, x, z,
## degrees, height above the floor].
const LISTED: Array = [
	["klavier", 2.5, 5.3, 0, 0.0],
	["klavierhocker", 2.5, 4.55, 180, 0.0],
	["orgel_spieltisch", 5.6, -4.85, 180, 0.0],
	["orgelbank", 5.6, -4.1, 0, 0.0],
	["orgelprospekt_klein", 7.35, 0.4, 90, 0.0],
	["pendelleuchte_glocke", -5.2, -1.2, 0, WALL - FLOOR],
	["deckenleuchte_teller", 5.6, -4.3, 0, WALL - FLOOR],
	["wandleuchte_schirm", 0.4, 5.75, 0, 1.6],
]
## Seats at the instruments: [index in LISTED, height, instrument].
const STOOLS: Array = [[1, 0.475, "klavier"], [3, 0.512, "orgel"]]


## The house as a scene for the game: load() gives it under its path from now on.
static func put(catalog: InteriorCatalog = null, key := KEY) -> PackedScene:
	var root := build()
	var e := GlbMeta.extras(root)
	BuildingPlaces.use(key, str(e[&"plaetze_json"]), str(e[&"wasser_json"]))
	HouseSeats.clear()
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	scene.take_over_path(BuildingAssets.path(key))
	if catalog != null:
		catalog.read({key: ENTRY})
	return scene


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "testhaus"
	var places: Array = []
	var inner := _inner()
	for p: Array in PIECES:
		_piece(inner, places, p)
	for stool: Array in STOOLS:
		places.append(_stool(stool))
	_part(root, "testhaus_innen", inner)
	_part(root, "testhaus_aussen", _shell())
	var water: Array = [
		_basin("becken", _corners(BASIN), BASIN_BED), _basin("whirlpool", _circle(), TUB_BED)
	]
	var ex := {"etagen": 1, "etagenhoehe_m": 3.0, "plaetze_json": JSON.stringify(places)}
	ex["wasser_json"] = JSON.stringify(water)
	ex["einrichtung_json"] = JSON.stringify(_list())
	root.set_meta(&"extras", ex)
	return root


static func _list() -> Dictionary:
	var out := {"teile": [], "orte": []}
	for p: Array in LISTED:
		var at := [out["teile"].size(), 0, p[1], -float(p[2]), FLOOR + float(p[4]), p[3]]
		(out["orte"] as Array).append(at)
		(out["teile"] as Array).append(p[0])
	return out


## The seat at an instrument.
static func _stool(stool: Array) -> Dictionary:
	var p: Array = LISTED[int(stool[0])]
	var rec := {"art": "sitz", "teil": p[0], "e": 0, "grad": p[3], "instrument": stool[2]}
	rec.merge({"x": p[1], "y": -float(p[2]), "z": FLOOR + float(stool[1])})
	return rec


static func _part(root: Node3D, part: String, mesh: ArrayMesh) -> void:
	var node := MeshInstance3D.new()
	node.name = part
	mesh.resource_name = part
	node.mesh = mesh
	root.add_child(node)
	node.owner = root


static func _basin(art: String, rim: PackedVector2Array, bed: float) -> Dictionary:
	var pts: Array = []
	for p: Vector2 in rim:
		pts.append([p.x, -p.y])
	return {"art": art, "e": 0, "umriss": pts, "spiegel_z": LEVEL, "grund_z": bed}


static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


static func _circle() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in 12:
		out.append(TUB + Vector2.from_angle(TAU * i / 12.0) * TUB_R)
	return out


## Floor with both basins cut out, basin walls and steps, ceiling lamps' light strips.
static func _inner() -> ArrayMesh:
	var tiles := _tool()
	var floor_top := PackedVector2Array(_corners(Rect2(-7.8, -5.8, 15.6, 11.6)))
	for x: float in [-7.8, TUB.x, BASIN.get_center().x]:
		var next := {-7.8: TUB.x, TUB.x: BASIN.get_center().x}.get(x, 7.8) as float
		var strip := _corners(Rect2(x, -5.8, next - x, 11.6))
		for part: PackedVector2Array in Geometry2D.intersect_polygons(floor_top, strip):
			for a: PackedVector2Array in Geometry2D.clip_polygons(part, _corners(BASIN)):
				for b: PackedVector2Array in Geometry2D.clip_polygons(a, _circle()):
					_flat(tiles, b, FLOOR, NeonPalette.WINDOW_WARM.lerp(Color.WHITE, 0.6))
	_tub(tiles, _corners(BASIN), BASIN_BED)
	_tub(tiles, _circle(), TUB_BED)
	var n := int((FLOOR - BASIN_BED) / 0.25)
	for k: int in range(1, n):
		var z := BASIN.end.y - STEP_DEPTH * k
		var step := AABB(
			Vector3(BASIN.position.x, BASIN_BED, z),
			Vector3(STEP_WIDTH, FLOOR - 0.25 * k - BASIN_BED, STEP_DEPTH)
		)
		_box(tiles, step, Color.WHITE)
	return _done(tiles)


## Walls and floor of a basin.
static func _tub(st: SurfaceTool, rim: PackedVector2Array, bed: float) -> void:
	var tile := NeonPalette.WATER_SPARK.lerp(Color.WHITE, 0.45)
	_flat(st, rim, bed, tile)
	for i: int in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var quad := [
			Vector3(a.x, bed, a.y),
			Vector3(b.x, bed, b.y),
			Vector3(b.x, FLOOR, b.y),
			Vector3(a.x, FLOOR, a.y)
		]
		_quad(st, quad, tile.darkened(0.12))


static func _shell() -> ArrayMesh:
	var st := _tool()
	var wall := NeonPalette.SAND.lerp(Color.WHITE, 0.5)
	_box(st, AABB(Vector3(-8, 0, 5.8), Vector3(16, WALL, 0.2)), wall)
	_box(st, AABB(Vector3(-8, 0, -6), Vector3(0.2, WALL, 12)), wall)
	_box(st, AABB(Vector3(7.8, 0, -6), Vector3(0.2, WALL, 12)), wall)
	_box(st, AABB(Vector3(-8, 0, -6), Vector3(2.1, WALL, 0.2)), wall)
	_box(st, AABB(Vector3(-4.1, 0, -6), Vector3(12.1, WALL, 0.2)), wall)
	_box(st, AABB(Vector3(-5.9, 2.5, -6), Vector3(1.8, WALL - 2.5, 0.2)), wall)
	_box(st, AABB(Vector3(-8, WALL, -6), Vector3(16, 0.2, 12)), wall.darkened(0.2))
	return _done(st)


## One piece of furniture into [param mesh], its seat points into [param places].
static func _piece(mesh: ArrayMesh, places: Array, p: Array) -> void:
	var teil := str(p[0])
	var node := (load(FURNITURE % teil) as PackedScene).instantiate() as Node3D
	var xf := Transform3D(
		Basis(Vector3.UP, int(p[3]) * PI * 0.5), Vector3(float(p[1]), FLOOR, float(p[2]))
	)
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name.ends_with("_fern"):
			continue
		for s: int in mi.mesh.get_surface_count():
			var st := SurfaceTool.new()
			st.append_from(mi.mesh, s, xf * SeatPoint._frame(mi, node))
			st.set_material(mi.mesh.surface_get_material(s))
			st.commit(mesh)
	for art: String in [SeatPoint.SEAT, SeatPoint.BED]:
		for q: Node3D in SeatPoint._places(node, "%s_%s" % [teil, art]):
			var at := xf * SeatPoint._local(q, node)
			var rec := {"art": art, "teil": teil, "e": 0, "grad": int(p[3]) * 90}
			rec.merge({"x": at.x, "y": -at.z, "z": at.y})
			places.append(rec)
	node.free()


static func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _done(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	st.generate_tangents()
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.resource_name = "testhaus_wand"
	st.set_material(mat)
	return st.commit()


static func _flat(st: SurfaceTool, poly: PackedVector2Array, y: float, color: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for i: int in range(0, idx.size(), 3):
		var a := poly[idx[i]]
		var b := poly[idx[i + 1]]
		var c := poly[idx[i + 2]]
		if (b - a).cross(c - a) < 0.0:
			var t := b
			b = c
			c = t
		for q: Vector2 in [a, b, c]:
			st.set_color(color)
			st.set_uv(q)
			st.add_vertex(Vector3(q.x, y, q.y))


static func _quad(st: SurfaceTool, q: Array, color: Color) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(color)
		st.set_uv(Vector2(i & 1, i >> 1))
		st.add_vertex(q[i])


static func _box(st: SurfaceTool, box: AABB, color: Color) -> void:
	var a := box.position
	var b := box.end
	var faces := [
		[Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), b, Vector3(a.x, b.y, b.z)],
		[a, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z)],
		[a, Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)],
		[Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), b],
		[Vector3(a.x, a.y, b.z), a, Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z)],
		[Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), b, Vector3(b.x, b.y, a.z)],
	]
	for f: Array in faces:
		_quad(st, f, color)
