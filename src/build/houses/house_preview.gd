class_name HousePreview
extends Node3D
## Vorschau der Haus- und Grünwerkzeuge in der Welt: Geisterhaus (cyan = passt, rot = belegt),
## Hervorhebung des Hauses unter dem Zeiger, Umriss des Blocks, Pinselring.

const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)
const OUTLINE := Color(NeonPalette.NEON_PINK, 0.8)
const RING_Y := 0.5
const RING_W := 0.8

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


## Geisterhaus [key] bei [pos] mit Drehung [rot] (Grad).
func show_ghost(key: String, pos: Vector2, rot: float, ok: bool) -> void:
	if key != _ghost_key:
		_ghost.mesh = BuildingAssets.near_mesh(key)
		_ghost_key = key
	_ghost.transform = BuildingOverrides.transform_of({"x": pos.x, "z": pos.y, "rot": rot})
	_ghost.material_override = _valid_mat if ok else _invalid_mat
	_ghost.visible = _ghost.mesh != null


func hide_ghost() -> void:
	_ghost.visible = false


## Rote oder cyanfarbene Körper über den Umrissen [polys] (Haus unter dem Zeiger).
func show_polys(polys: Array[PackedVector2Array], ok: bool) -> void:
	_shape.mesh = RoadPreview.prisms(polys) if not polys.is_empty() else null
	_shape.material_override = _valid_mat if ok else _invalid_mat


## Linienzug um [poly] (Block) in [color].
func show_outline(poly: PackedVector2Array, color: Color = OUTLINE) -> void:
	_shape.mesh = ring_mesh(poly)
	_shape.material_override = RoadProvisional._ghost_material(color)


## Pinselring um [center] mit Halbmesser [radius].
func show_circle(center: Vector2, radius: float, ok: bool = true) -> void:
	var pts := PackedVector2Array()
	for i: int in 48:
		pts.append(center + Vector2.from_angle(TAU * float(i) / 48.0) * radius)
	_shape.mesh = ring_mesh(pts)
	_shape.material_override = _valid_mat if ok else _invalid_mat


func clear() -> void:
	_ghost.visible = false
	_shape.mesh = null


## Band der Breite [constant RING_W] entlang des geschlossenen Zugs [poly].
static func ring_mesh(poly: PackedVector2Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := poly.size()
	for i: int in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var side := (b - a).normalized().orthogonal() * RING_W
		var base := v.size()
		for q: Vector2 in [a - side, a + side, b + side, b - side]:
			v.append(Vector3(q.x, RING_Y, q.y))
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
