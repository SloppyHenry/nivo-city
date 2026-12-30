class_name HousePreview
extends Node3D
## In-world preview of the house and greenery tools: ghost house (cyan = fits, red = taken),
## highlight of the house under the pointer, block outline, brush ring.

const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)
const OUTLINE := Color(NeonPalette.NEON_PINK, 0.8)
const RING_Y := 0.5
const RING_W := 0.8
## Longest straight piece of a ring in m, so it follows the terrain.
const RING_STEP := 4.0

## Knows the terrain ([member HouseCells.ground]); null = height 0.
var cells: HouseCells

var _ghost := MeshInstance3D.new()
var _shape := MeshInstance3D.new()
var _ghost_key := ""
var _valid_mat := RoadProvisional._ghost_material(VALID)
var _invalid_mat := RoadProvisional._ghost_material(INVALID)


func _ready() -> void:
	for n: MeshInstance3D in [_ghost, _shape]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	_ghost.visible = false


## Ghost house [key] at [pos] with rotation [rot] (degrees), [param lift] m above the ground.
func show_ghost(key: String, pos: Vector2, rot: float, ok: bool, lift: float = 0.0) -> void:
	if key != _ghost_key:
		_ghost.mesh = BuildingAssets.near_mesh(key)
		_ghost_key = key
	var xf := BuildingOverrides.transform_of({"x": pos.x, "z": pos.y, "rot": rot})
	if _ground() != null:
		var foot := BuildingOverrides.footprint_of(xf, BuildingAssets.rect(key))
		xf.origin.y = ParkingGround.of_building(key.get_slice("/", 0), _ground(), pos, foot)
	xf.origin.y += lift
	_ghost.transform = xf
	_ghost.material_override = _valid_mat if ok else _invalid_mat
	_ghost.visible = _ghost.mesh != null


func _ground() -> GroundHeight:
	return cells.ground if cells != null else null


func hide_ghost() -> void:
	_ghost.visible = false


## Red or cyan bodies over the outlines [polys] (house under the pointer).
func show_polys(polys: Array[PackedVector2Array], ok: bool) -> void:
	_shape.mesh = RoadPreview.prisms(polys, _ground()) if not polys.is_empty() else null
	_shape.material_override = _valid_mat if ok else _invalid_mat


## Linienzug um [poly] (Block) in [color].
func show_outline(poly: PackedVector2Array, color: Color = OUTLINE) -> void:
	_shape.mesh = ring_mesh(poly, _ground())
	_shape.material_override = RoadProvisional._ghost_material(color)


## Red band over the street [param pts], [param width] m wide; also through the terrain, so
## a tunnel shows from above.
func show_street(pts: Array[Vector3], width: float) -> void:
	var raised: Array[Vector3] = []
	for p: Vector3 in pts:
		raised.append(p + Vector3(0.0, 0.5, 0.0))
	var band := ViewLines.new()
	band.polyline(raised, Color.WHITE, width)
	var mat := RoadProvisional._ghost_material(Color(NeonPalette.SIGNAL_RED, 0.55))
	mat.no_depth_test = true
	_shape.mesh = band.mesh()
	_shape.material_override = mat


## Brush ring around [center] with radius [radius].
func show_circle(center: Vector2, radius: float, ok: bool = true) -> void:
	var pts := PackedVector2Array()
	for i: int in 48:
		pts.append(center + Vector2.from_angle(TAU * float(i) / 48.0) * radius)
	_shape.mesh = ring_mesh(pts, _ground())
	_shape.material_override = _valid_mat if ok else _invalid_mat


func clear() -> void:
	_ghost.visible = false
	_shape.mesh = null


## Band of width [constant RING_W] along the closed polyline [poly], just above
## [param on] (null = height 0).
static func ring_mesh(poly: PackedVector2Array, on: GroundHeight = null) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := poly.size()
	for i: int in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var side := (b - a).normalized().orthogonal() * RING_W
		var steps := maxi(1, ceili(a.distance_to(b) / RING_STEP)) if on != null else 1
		for k: int in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			for q: Vector2 in [p - side, p + side]:
				var y := on.height_at(q.x, q.y) if on != null else 0.0
				v.append(Vector3(q.x, y + RING_Y, q.y))
			if k > 0:
				var e := v.size() - 4
				idx.append_array([e, e + 1, e + 3, e, e + 3, e + 2])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
