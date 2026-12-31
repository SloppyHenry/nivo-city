extends "res://tests/test_case.gd"
## A tour of the stairs of every house model: along each flight (`treppenlaeufe`) nobody looks
## into the open, except through a window or the door to the street.

const EYE := 1.6
const FAR := 200.0
## Looks around (per turn) and up, as rise per metre.
const TURNS := 16
const RISES: Array[float] = [0.0, 0.5, 1.0, 1.8, 3.5]
## The way through a door to the street: half its width and its height (m).
const DOOR_HALF := 1.8
const DOOR_HIGH := 3.4
## Stairs that are open to the air by design.
const OPEN_AIR: PackedStringArray = ["stadtbauten/parkhaus", "ruine/ruine_wachturm"]
## Models whose hut on the roof lacks a whole side wall, seen from the street as well. A model
## that is mended has to leave this list.
const NO_ROOF_WALL: PackedStringArray = [
	"altstadt/eckhaus_63",
	"altstadt/haus_durchfahrt",
	"bahnhofsviertel/motel",
	"bahnhofsviertel/pfandhaus_wohnen",
	"hinterhoefe/hinterhaus",
	"koreatown/pc_bang",
	"kulturmeile/plattenladen",
	"kulturmeile/plattenladen_wohnen",
	"nachtleben/rooftop_bar",
	"vergnuegen/cocktailbar",
	"villen/villa_artdeco",
	"villen/villa_modern",
]

var _scene_doors: Array = []
var _windows: TriangleMesh = null


func test_no_view_into_the_open_from_any_stairs() -> void:
	var cat := InteriorCatalog.load_file()
	var toured := 0
	for key: String in cat.keys():
		var way := _flights(key)
		if way.is_empty() or OPEN_AIR.has(key):
			continue
		var scene := load(BuildingAssets.path(key)) as PackedScene
		var m := InteriorModel.from_scene(key, scene, cat.entry(key))
		if m.room_meta["dach_offen"]:
			continue
		toured += 1
		_scene_doors = cat.entry(key).get("tueren", [])
		_windows = _panes(scene)
		var bad := _tour(m, way)
		if NO_ROOF_WALL.has(key):
			assert_false(bad.is_empty(), key + ": Wand ist da, bitte aus NO_ROOF_WALL nehmen")
			bad = _below(bad, m)
		assert_true(
			bad.is_empty(), "%s: %d Blicke ins Freie, z. B. %s" % [key, bad.size(), bad.slice(0, 3)]
		)
	assert_true(toured > 80, "%d Häuser" % toured)


func test_the_floor_follows_the_figure() -> void:
	var key := "stadtbauten/gruenderzeit"
	var entry := InteriorCatalog.load_file().entry(key)
	var m := InteriorModel.from_scene(key, load(BuildingAssets.path(key)) as PackedScene, entry)
	assert_eq(m.stairwell.floor_for(1.0, 0, m.floors), 0)
	assert_eq(m.stairwell.floor_for(2.4, 0, m.floors), 1)
	assert_eq(m.stairwell.floor_for(2.4, 1, m.floors), 1)
	assert_eq(m.stairwell.floor_for(99.0, 1, m.floors), m.floors - 1)


## Of [param bad] what is not on the last flight up to the roof.
func _below(bad: PackedStringArray, m: InteriorModel) -> PackedStringArray:
	var out := PackedStringArray()
	var top := (maxi(m.floors, m.stair_levels()) - 1) * m.floor_height + EYE
	for line: String in bad:
		if float(line.get_slice(",", 1)) < top + 0.2:
			out.append(line)
	return out


func test_the_wall_between_the_flights_is_plastered() -> void:
	var cat := InteriorCatalog.load_file()
	for key: String in ["stadtbauten/gruenderzeit", "altstadt/haus_fachwerk"]:
		var scene := load(BuildingAssets.path(key)) as PackedScene
		var m := InteriorModel.from_scene(key, scene, cat.entry(key))
		var plaster := 0
		for mesh: ArrayMesh in m.floor_data(0, false)["meshes"]:
			for s: int in mesh.get_surface_count():
				plaster += int(mesh.surface_get_material(s) == StairSpine.PLASTER)
		assert_true(plaster > 0, key)


## The points of all flights of model [param key] (model local).
func _flights(key: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not BuildingAssets.exists(key):
		return out
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	var raw := str(GlbMeta.extras(root).get(InteriorStairwell.FLIGHTS, ""))
	root.free()
	var list: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	for flight: Dictionary in list if list is Array else []:
		for p: Array in flight.get("weg", []):
			out.append(Vector3(float(p[0]), float(p[2]), -float(p[1])))
	return out


## All looks from the points [param way] that hit nothing, as "point -> direction".
func _tour(m: InteriorModel, way: PackedVector3Array) -> PackedStringArray:
	var bad := PackedStringArray()
	var solids := {}
	for p: Vector3 in way:
		var index := 0
		if m.stairwell != null:
			index = clampi(roundi((p.y - 0.3) / m.floor_height), 0, m.floors - 1)
		elif m.floors > 1:
			index = clampi(floori(p.y / m.floor_height), 0, m.floors - 1)
		if not solids.has(index):
			solids = {index: _solid(m, index)}
		var from := p + Vector3.UP * EYE
		for rise: float in RISES:
			for turn: int in TURNS:
				var flat := Vector3.RIGHT.rotated(Vector3.UP, (turn + 0.5) * TAU / TURNS)
				var dir := (flat + Vector3.UP * rise).normalized()
				var hit := (solids[index] as TriangleMesh).intersect_segment(from, from + dir * FAR)
				if (
					hit.is_empty()
					and not _through_glass(from, dir)
					and not _through_a_door(from, dir)
				):
					bad.append("E%d %s -> %s" % [index, from.snappedf(0.01), dir.snappedf(0.01)])
	return bad


## What stands while floor [param index] is loaded, with the shut doors of the stairwell.
func _solid(m: InteriorModel, index: int) -> TriangleMesh:
	var tris := PackedVector3Array()
	var data := m.floor_data(index, false)
	for mesh: ArrayMesh in data["meshes"] + data["huelle"]:
		tris.append_array(mesh.get_faces())
	for leaf: Dictionary in m.leaves:
		if m.stairwell == null or int(leaf["etage"]) == index or InteriorStairwell.of_stairs(leaf):
			for v: Vector3 in (leaf["mesh"] as ArrayMesh).get_faces():
				tris.append(v + (leaf["pos"] as Vector3))
	var out := TriangleMesh.new()
	out.create_from_faces(tris)
	return out


func _through_a_door(from: Vector3, dir: Vector3) -> bool:
	for d: Dictionary in _scene_doors:
		var out: Vector3 = d["richtung"]
		var at: Vector3 = d["pos"]
		var toward := dir.dot(out)
		if toward < 0.001:
			continue
		var hit := from + dir * ((at - from).dot(out) / toward)
		var side := Vector2(hit.x - at.x, hit.z - at.z).length()
		if side < DOOR_HALF and hit.y - at.y < DOOR_HIGH:
			return true
	return false


## Sash windows are parts of their own; inside nothing stands in their frame.
func _panes(scene: PackedScene) -> TriangleMesh:
	var tris := PackedVector3Array()
	var root := scene.instantiate() as Node3D
	for node: Node in root.find_children("*_schiebefenster_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		tris.append_array(
			Transform3D(Basis.IDENTITY, InteriorModel._local_pos(root, mi)) * mi.mesh.get_faces()
		)
	root.free()
	if tris.is_empty():
		return null
	var out := TriangleMesh.new()
	out.create_from_faces(tris)
	return out


func _through_glass(from: Vector3, dir: Vector3) -> bool:
	return _windows != null and not _windows.intersect_segment(from, from + dir * FAR).is_empty()
