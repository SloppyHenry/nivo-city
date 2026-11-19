class_name WorldGround
extends Node3D
## Leichte Umgebung bis zum Horizont (P5): eine große flache Bodenfläche mit
## Feldern, Wiesen, Wäldern, Seen und Flüssen aus der Weltkarte
## (`resources/world/world_map.json`). Kein Gelände, alles flach knapp unter
## der Straßenebene; der Nebel blendet den Rand aus.

const MAP := "res://resources/world/world_map.json"
## Kantenlänge der Grundfläche (Weltkarte reicht von -5000 bis 5000 m).
const SIZE := 10000.0
## Höhen der Schichten (Abstände groß genug gegen Z-Flimmern in der Ferne).
const Y_BASE := -0.6
const Y_LAND := -0.4
const Y_WATER := -0.2
## Flüsse nur als Band dieser Mindestbreite (m).
const MIN_RIVER := 8.0

## Landnutzung -> Farbe; unbekannte Arten werden übersprungen.
const LAND_COLORS := {
	"field": NeonPalette.FIELD,
	"meadow": NeonPalette.MEADOW,
	"forest": NeonPalette.FOREST,
	"dead": NeonPalette.WASTELAND,
	"waste": NeonPalette.WASTELAND,
	"salt": NeonPalette.SAND,
}

## Nach [method build]: Name der Schicht -> Dreieckzahl.
var tri_counts := {}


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


static func load_map(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Dreiecke eines Polygons aus [x, z]-Punkten auf Höhe [y].
static func polygon_tris(points: Array, y: float) -> PackedVector3Array:
	var poly := PackedVector2Array()
	for p: Array in points:
		poly.append(Vector2(float(p[0]), float(p[1])))
	var out := PackedVector3Array()
	var idx := Geometry2D.triangulate_polygon(poly)
	for i: int in idx:
		out.append(Vector3(poly[i].x, y, poly[i].y))
	return out


## Band der Breite [width] entlang einer Polylinie ([x, z, ...]-Punkte).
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
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat
