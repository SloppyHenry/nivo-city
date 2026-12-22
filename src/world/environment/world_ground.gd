@tool
class_name WorldGround
extends Node3D
## Light surroundings up to the horizon: one large flat ground area with
## fields, meadows, forests, lakes and rivers from the world map
## (`resources/world/world_map.json`). No terrain, everything flat just below
## the street level; the fog hides the edge.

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

## After [method build]: layer name -> triangle count.
var tri_counts := {}

var _fresh_water: MeshInstance3D


func _ready() -> void:
	build()


func build() -> void:
	var data := load_map(MAP)
	if data.is_empty():
		return
	_add_base()
	var by_color := {}
	for lu: Dictionary in data.get("land_use", []):
		var kind: String = lu.get("kind", "")
		if LAND_COLORS.has(kind):
			var tris: PackedVector3Array = by_color.get(kind, PackedVector3Array())
			tris.append_array(polygon_tris(lu["polygon"], Y_LAND))
			by_color[kind] = tris
	for kind: String in by_color:
		_add_tris("Land_" + kind, by_color[kind], LAND_COLORS[kind])
	var water := PackedVector3Array()
	for lake: Dictionary in data.get("lakes", []):
		water.append_array(polygon_tris(lake["polygon"], Y_WATER))
	for river: Dictionary in data.get("rivers", []):
		var w := maxf(float(river.get("width", MIN_RIVER)), MIN_RIVER)
		water.append_array(ribbon_tris(river["points"], w, Y_WATER))
	_add_tris("Wasser", water, NeonPalette.WATER)
	if not Engine.is_editor_hint():
		var mist := WaterMist.create(water)
		mist.position.y = MIST_DROP
		add_child(mist)
		_add_fresh_water(data)


## The same water with the new surface; one of the two is visible ([member WaterMaterial.fresh]).
func _add_fresh_water(data: Dictionary) -> void:
	var arrays := CityWater.build(data, Y_WATER, MIN_RIVER)
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_fresh_water = MeshInstance3D.new()
	_fresh_water.name = "WasserNeu"
	_fresh_water.mesh = mesh
	var mat := WaterMaterial.new(WaterMaterial.Kind.CITY)
	_fresh_water.material_override = mat
	_fresh_water.layers = 1 << (CityMirror.WATER_LAYER - 1)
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


func _add_base() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	var inst := MeshInstance3D.new()
	inst.name = "Grund"
	inst.mesh = plane
	inst.position = Vector3(0.0, Y_BASE, 0.0)
	inst.material_override = _flat(NeonPalette.GRASS)
	(inst.material_override as StandardMaterial3D).next_pass = RoadTextures.snow_pass()
	add_child(inst)


func _add_tris(label: String, tris: PackedVector3Array, color: Color) -> void:
	tri_counts[label] = tris.size() / 3
	if tris.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	var normals := PackedVector3Array()
	normals.resize(tris.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = mesh
	inst.material_override = _flat(color)
	# Snow on land, not on the water.
	if label != "Wasser":
		(inst.material_override as StandardMaterial3D).next_pass = RoadTextures.snow_pass()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat
