class_name SeaView
extends Node3D
## Surface of the sea, the wide rivers and the canals a map paints into its height grid (`wasser`,
## level [constant HeightField.SEA_LEVEL]): one sheet per terrain tile with the same water as
## rivers and lakes ([WaterMaterial]) and the ground mist over it. Rust says which cells are sea
## and lays few large pieces over them ([method WaterQuery.sea_sheet]); the terrain below shows
## the real bed. Child of [TerrainView].

## Height of the sheet: like all map water [constant TerrainMesh.SINK] below its level, and a
## hair below the rivers that run into it on the same level.
const Y := HeightField.SEA_LEVEL - TerrainMesh.SINK - 0.01
## One place for the mirror per this many cells ([CityMirror]).
const SPOT := 8
## The sea at the border of a map goes on this far (m), beyond the edge of [WorldGround].
const REACH := 6000.0

var _mat := WaterMaterial.new(WaterMaterial.Kind.LAKE)
## Outside the map there is no bed.
var _mat_far := WaterMaterial.new(WaterMaterial.Kind.CITY)
var _tiles := {}
var _places := {}
var _far: MeshInstance3D
var _changed := false


func _ready() -> void:
	name = "Meer"


## Water materials (the map editor brightens them).
func materials() -> Array[ShaderMaterial]:
	return [_mat, _mat_far]


## Lays the sheet over the sea in tile [param t] of [param f]; without sea there is none.
func set_tile(f: HeightField, t: Vector2i) -> void:
	WaterQuery.follow(f)
	var n := HeightField.TILE
	var parts := WaterQuery.sea_sheet(Rect2i(t * n, Vector2i(n, n)), Y, SPOT)
	if parts.is_empty() or (parts[0] as PackedVector3Array).is_empty():
		_clear(t)
		return
	var tris: PackedVector3Array = parts[0]
	var mesh := _mesh(tris + (parts[1] as PackedVector3Array))
	var inst: MeshInstance3D = _tiles.get(t)
	if inst == null:
		inst = _sheet("Meer_%d_%d" % [t.x, t.y], _mat)
		_tiles[t] = inst
	inst.mesh = mesh
	for c: Node in inst.get_children():
		c.free()
	inst.add_child(WaterMist.create(tris))
	_places[t] = parts[2]
	_changed = true


## After a round of [method set_tile]: the sea outside the map and the mirror follow.
func finish() -> void:
	if not _changed or not is_inside_tree():
		return
	_changed = false
	var beyond := WaterQuery.sea_beyond(REACH)
	if _far != null:
		_far.free()
		_far = null
	if not beyond.is_empty():
		_far = _sheet("MeerDraussen", _mat_far)
		var tris := outside(beyond)
		_far.mesh = _mesh(tris)
		_far.add_child(WaterMist.create(tris))
	var places := PackedVector3Array()
	for p: PackedVector3Array in _places.values():
		places.append_array(p)
	var mats: Array[WaterMaterial] = [_mat, _mat_far]
	CityMirror.of(get_parent().get_parent() as Node3D).serve(self, places, mats)


## Triangles over the areas [param beyond] outside the map.
static func outside(beyond: Array[Rect2]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r: Rect2 in beyond:
		var a := Vector3(r.position.x, Y, r.position.y)
		var b := Vector3(r.end.x, Y, r.position.y)
		var c := Vector3(r.end.x, Y, r.end.y)
		var d := Vector3(r.position.x, Y, r.end.y)
		out.append_array([a, b, c, a, c, d])
	return out


func _clear(t: Vector2i) -> void:
	if not _tiles.has(t):
		return
	(_tiles[t] as Node).queue_free()
	_tiles.erase(t)
	_places.erase(t)
	_changed = true


func _sheet(label: String, mat: WaterMaterial) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.material_override = mat
	inst.layers = 1 << (CityMirror.WATER_LAYER - 1)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


static func _mesh(tris: PackedVector3Array) -> ArrayMesh:
	var up := PackedVector3Array()
	up.resize(tris.size())
	up.fill(Vector3.UP)
	var deep := PackedColorArray()
	deep.resize(tris.size())
	deep.fill(Color(1.0, 0.0, 0.0, 0.0))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = tris
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_COLOR] = deep
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
