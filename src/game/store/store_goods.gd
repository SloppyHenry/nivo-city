class_name StoreGoods
extends Node3D
## All pieces on the shelves of a shop: one [MultiMesh] per ware, big furniture as its real
## model. Pieces somebody took are hidden, the last of a compartment first.

const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## `art` of a compartment with exhibited furniture.
const SHOW := "schau"
## Beyond this distance (m) goods are not drawn.
const SEEN_M := 32.0

## Compartment -> [ware id, first instance, pieces].
var _where: Array[Array] = []
var _places: Dictionary[String, Array] = {}
var _meshes: Dictionary[String, MultiMesh] = {}
## Missing pieces per compartment, as shown now.
var _missing: PackedInt32Array = []


## Puts up the goods of [param plan] at [param pieces] ([method StoreRules.pieces]);
## [param wares] maps ids to catalog entries.
func setup(plan: Dictionary, pieces: PackedFloat32Array, wares: Dictionary) -> void:
	var next := 0
	for f: Dictionary in plan["faecher"]:
		var id := str(f["ware"])
		var count := int(f["platz"])
		if str(f["art"]) == SHOW:
			_where.append([id, -1, count])
			_exhibit(f, id)
			next += count
			continue
		var list: Array = _places.get_or_add(id, [])
		_where.append([id, list.size(), count])
		for i: int in range(next, next + count):
			var at := i * 4
			list.append(
				StoreMesh.placed(pieces[at], pieces[at + 1], pieces[at + 2], pieces[at + 3])
			)
		next += count
	_missing.resize(_where.size())
	for id: String in _places:
		var mesh := StoreShapes.mesh_of(wares.get(id, {"id": id}), plan["masse"][id])
		if mesh != null:
			_hang(id, mesh)


## Shows compartment [param i] with [param count] pieces less.
func set_missing(i: int, count: int) -> void:
	if i < 0 or i >= _where.size() or _missing[i] == count:
		return
	_missing[i] = count
	var w := _where[i]
	if int(w[1]) < 0 or not _meshes.has(w[0]):
		return
	var mm := _meshes[w[0]]
	for k: int in int(w[2]):
		var at := int(w[1]) + k
		mm.set_instance_transform(at, GONE if k >= int(w[2]) - count else _places[w[0]][at])


## All compartments as [param gaps] ([[compartment, missing]]) say, the others full.
func show_gaps(gaps: Array) -> void:
	var now := {}
	for g: Array in gaps:
		now[int(g[0])] = int(g[1])
	for i: int in _where.size():
		set_missing(i, int(now.get(i, 0)))


func left(i: int) -> int:
	return int(_where[i][2]) - _missing[i]


## Where the next piece of compartment [param i] stands (local); its middle when empty.
func next_piece(i: int) -> Transform3D:
	var w := _where[i]
	var k := left(i) - 1
	if int(w[1]) < 0 or k < 0:
		return Transform3D.IDENTITY
	return _places[w[0]][int(w[1]) + k]


func _hang(id: String, mesh: Mesh) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = _places[id].size()
	for i: int in mm.instance_count:
		mm.set_instance_transform(i, _places[id][i])
	_meshes[id] = mm
	var node := MultiMeshInstance3D.new()
	node.name = "Ware_" + id.validate_node_name()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN_M
	add_child(node)


func _exhibit(f: Dictionary, id: String) -> void:
	var node := HomeFurnishing.instantiate_piece(id)
	if node == null:
		return
	node.transform = StoreMesh.placed(float(f["x"]), float(f["y"]), float(f["z"]), float(f["grad"]))
	InteriorLook.tune_node(node)
	add_child(node)
