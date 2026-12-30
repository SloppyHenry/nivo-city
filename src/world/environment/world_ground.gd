@tool
class_name WorldGround
extends Node3D
## Light surroundings up to the horizon: one large flat ground area with
## fields, meadows, forests, lakes and rivers from the world map
## (`resources/world/world_map.json`). No terrain, everything flat just below
## the street level; the fog hides the edge.

const GROUP := &"world_ground"
const MAP := "res://resources/world/world_map.json"
## Edge length of the ground area (the world map spans -5000 to 5000 m).
const SIZE := 10000.0
## Layer heights (gaps large enough against z-fighting in the distance).
const Y_BASE := -0.6
const Y_LAND := -0.4
const Y_WATER := -0.2
## Keeps the lowest mist layer off the usual level of edited rivers (it would flicker there).
const MIST_DROP := -0.07
## Rivers only as a band of this minimum width (m).
const MIN_RIVER := 8.0

## Land use -> color; unknown kinds are skipped.
const LAND_COLORS := {
	"field": NeonPalette.FIELD,
	"meadow": NeonPalette.MEADOW,
	"forest": NeonPalette.FOREST,
	"dead": NeonPalette.WASTELAND,
	"waste": NeonPalette.WASTELAND,
	"salt": NeonPalette.SAND,
}

## Harbour basins of the shown map ([HarbourView]); the river beds are cut out there.
static var harbours: HarbourBasins = null

## After [method build]: layer name -> triangle count.
var tri_counts := {}

var _fresh_water: MeshInstance3D
## Triangles of the city water and the mist over them.
var _water := PackedVector3Array()
var _mist: WaterMist
## Mask of the deep city water ([CityBed.mask]); empty in the editor and without the library.
var _holes := {}
## Land triangles per color name, kept for cutting them anew ([method cut_for_map]).
var _land := {}
## Tiles near openings ([method GroundTiles.merged]) and the materials.
var _tiles := {}
var _mats := GroundMats.new()
## Areas outside the map where its sea goes on ([method GroundCut.mask]).
var _beyond: Array[PackedVector2Array] = []
var _ground_parts: Array[Node] = []
var _has_pools := false
var _data := {}
var _bed: MeshInstance3D


func _ready() -> void:
	add_to_group(GROUP)
	build()


func build() -> void:
	var data := load_map(MAP)
	if data.is_empty():
		return
	_data = data
	if not Engine.is_editor_hint():
		WaterQuery.use_city(data, MIN_RIVER)
		WaterQuery.with_covered(
			func() -> void:
				_holes = CityBed.mask()
				_mats.holes = _holes
				_beyond = GroundCut.beyond(GroundCut.current)
				_add_bed()
		)
	for lu: Dictionary in data.get("land_use", []):
		var kind: String = lu.get("kind", "")
		if LAND_COLORS.has(kind):
			var tris: PackedVector3Array = _land.get(kind, PackedVector3Array())
			tris.append_array(polygon_tris(lu["polygon"], Y_LAND))
			_land[kind] = tris
	_tiles = GroundTiles.merged(_holes, GroundCut.current)
	_add_ground()
	var water := PackedVector3Array()
	for lake: Dictionary in data.get("lakes", []):
		water.append_array(polygon_tris(lake["polygon"], Y_WATER))
	for river: Dictionary in data.get("rivers", []):
		var w := maxf(float(river.get("width", MIN_RIVER)), MIN_RIVER)
		water.append_array(ribbon_tris(river["points"], w, Y_WATER))
	_add_tris("Wasser", water, NeonPalette.WATER)
	if not Engine.is_editor_hint():
		_water = water
		_add_mist(GroundCut.current)
		_add_fresh_water(data)


## Surface of the rivers and lakes without the harbour basins; null without water.
func _surface() -> ArrayMesh:
	var arrays := CityWater.build(_data, Y_WATER, MIN_RIVER, _basins() + _beyond)
	if arrays.is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _basins() -> Array[PackedVector2Array]:
	return [] as Array[PackedVector2Array] if harbours == null else harbours.outlines()


## The same water with the new surface; one of the two is visible ([member WaterMaterial.fresh]).
func _add_fresh_water(data: Dictionary) -> void:
	var mesh := _surface()
	if mesh == null:
		return
	_fresh_water = MeshInstance3D.new()
	_fresh_water.name = "WasserNeu"
	_fresh_water.mesh = mesh
	var mat := WaterMaterial.new(WaterMaterial.Kind.CITY)
	_fresh_water.material_override = mat
	_fresh_water.layers = 1 << (CityMirror.WATER_LAYER - 1)
	_show_sea(GroundCut.current)
	_fresh_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fresh_water)
	var places := CityWater.places(data, Y_WATER, WaterMesh.PLACE_STEP)
	var mats: Array[WaterMaterial] = [mat]
	(
		(func() -> void:
			if is_inside_tree():
				CityMirror.of(get_parent() as Node3D).serve(self, places, mats))
		. call_deferred()
	)
	Settings.changed.connect(_show_water)
	_show_water(&"graphics")


func _show_water(section: StringName) -> void:
	if section != &"graphics":
		return
	_fresh_water.visible = WaterMaterial.fresh
	(get_node("Wasser") as Node3D).visible = not WaterMaterial.fresh


static func load_map(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Triangles of a polygon of [x, z] points at height [y].
static func polygon_tris(points: Array, y: float) -> PackedVector3Array:
	var poly := PackedVector2Array()
	for p: Array in points:
		poly.append(Vector2(float(p[0]), float(p[1])))
	var out := PackedVector3Array()
	var idx := Geometry2D.triangulate_polygon(poly)
	for i: int in idx:
		out.append(Vector3(poly[i].x, y, poly[i].y))
	return out


## Band of width [width] along a polyline ([x, z, ...] points).
static func ribbon_tris(points: Array, width: float, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := points.size()
	if n < 2:
		return out
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i: int in n:
		var a: Array = points[maxi(i - 1, 0)]
		var b: Array = points[mini(i + 1, n - 1)]
		var d := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		var side := Vector2(-d.y, d.x) * width * 0.5
		var c := Vector2(float(points[i][0]), float(points[i][1]))
		left.append(Vector3(c.x + side.x, y, c.y + side.y))
		right.append(Vector3(c.x - side.x, y, c.y - side.y))
	for i: int in n - 1:
		out.append_array([left[i], right[i], right[i + 1], left[i], right[i + 1], left[i + 1]])
	return out


## Opens the ground over the beds of map waters ([param mask] from [method GroundCut.mask]).
## Called through the group [constant GROUP].
func cut_for_map(mask: Dictionary) -> void:
	var tiles := GroundTiles.merged(_holes, mask)
	var beyond := GroundCut.beyond(mask)
	var moved := beyond != _beyond
	_beyond = beyond
	if moved:
		dredge()
	if _mist != null:
		_add_mist(mask)
	if moved or tiles != _tiles:
		_tiles = tiles
		_add_ground()
	_mats.show_mask(mask)
	_show_sea(mask)


## Opens the ground over the basins of the houses ([HousePools]) and the ramps of underground
## car parks ([GroundOpenings]). Called through the group.
func open_pools() -> void:
	var any := not HousePools.list.is_empty() or GroundOpenings.in_buildings()
	if any or _has_pools:
		_has_pools = any
		_add_ground()


## Base plane and land, split into plain parts and parts with openings.
func _add_ground() -> void:
	for n: Node in _ground_parts:
		n.free()
	_ground_parts.clear()
	_mats.clear()
	var parts := GroundTiles.base(SIZE, Y_BASE, _tiles)
	_ground_parts.append(_add_tris("Grund", parts[0], NeonPalette.GRASS))
	_ground_parts.append(_add_tris("GrundLoch", parts[1], NeonPalette.GRASS))
	for kind: String in _land:
		parts = GroundTiles.split(_land[kind], _tiles)
		_ground_parts.append(_add_tris("Land_" + kind, parts[0], LAND_COLORS[kind]))
		_ground_parts.append(_add_tris("Land_" + kind + "_Loch", parts[1], LAND_COLORS[kind]))
	_ground_parts = _ground_parts.filter(func(n: Node) -> bool: return n != null)


func _add_tris(label: String, tris: PackedVector3Array, color: Color) -> MeshInstance3D:
	if label != "Wasser":
		tris = HousePools.cut(tris)
		if not _beyond.is_empty():
			tris = HarbourMesh.cut_triangles(tris, _beyond)
	tri_counts[label] = tris.size() / 3
	if tris.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	var normals := PackedVector3Array()
	normals.resize(tris.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	if label != "Wasser":
		arrays = GroundOpenings.cut(arrays)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = mesh
	# Snow on land, not on the water; the land is cut open over deep water.
	if label != "Wasser":
		var cut := label.ends_with("Loch")
		inst.material_override = _mats.ground(color) if cut else GroundMats.flat(color)
		SnowLayer.put_on(inst.material_override)
	else:
		inst.material_override = GroundMats.flat(color)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


## The harbour basins changed: rivers and their beds end at them. Called through the group.
func dredge() -> void:
	if not _data.is_empty():
		WaterQuery.with_covered(_add_bed)
	if _fresh_water != null:
		_fresh_water.mesh = _surface()


## Bed of rivers and lakes below the water ([CityBed]).
func _add_bed() -> void:
	if _bed != null:
		_bed.free()
	var arrays := CityBed.build(_data, MIN_RIVER, _basins() + _beyond)
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	_bed = inst
	inst.name = "Gewaesserbett"
	inst.mesh = mesh
	inst.material_override = _mats.bed(NeonPalette.WATER.darkened(0.55))
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


## The city rivers and their mist end where the map of [param mask] has a sea of its own.
func _show_sea(mask: Dictionary) -> void:
	if _fresh_water != null:
		GroundCut.show_sea(_fresh_water.material_override as ShaderMaterial, mask)


func _add_mist(mask: Dictionary) -> void:
	if _mist != null:
		_mist.free()
	_mist = WaterMist.create(HarbourMesh.cut_triangles(_water, _beyond))
	_mist.leave_out(mask)
	_mist.position.y = MIST_DROP
	add_child(_mist)
