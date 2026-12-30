class_name GroundPlates
extends RefCounted
## Base plane and land of the flat surroundings ([WorldGround]), split into plain parts and
## parts with openings. Cutting them takes long, so it is done in steps ([member steps]); the
## plates before stay until all new ones are ready.

## Corners cut per step (three per triangle).
const PIECE := 1500

var steps := StepQueue.new()
## Layer name -> triangle count.
var counts := {}

var _mats: GroundMats
var _shown: Array[MeshInstance3D] = []
var _fresh: Array[MeshInstance3D] = []


func _init(mats: GroundMats) -> void:
	_mats = mats


## Queues new plates under [param parent]: [param land] = triangles per kind, opened near
## [param tiles] and left out inside [param beyond] (the sea outside the map).
func start(
	parent: Node3D, land: Dictionary, tiles: Dictionary, beyond: Array[PackedVector2Array]
) -> void:
	drop()
	steps.add(
		func() -> void:
			var base := GroundTiles.base(WorldGround.SIZE, WorldGround.Y_BASE, tiles)
			_add_pair(["Grund", "GrundLoch"], base, NeonPalette.GRASS, beyond)
	)
	for kind: String in land:
		var labels: Array[String] = ["Land_" + kind, "Land_" + kind + "_Loch"]
		steps.add(
			func() -> void:
				var parts := GroundTiles.split(land[kind], tiles)
				_add_pair(labels, parts, WorldGround.LAND_COLORS[kind], beyond)
		)
	steps.add(_exchange.bind(parent))


## Forgets plates that are not shown yet.
func drop() -> void:
	steps.drop()
	for n: MeshInstance3D in _fresh:
		n.free()
	_fresh.clear()


## The two parts of one layer, right after this step.
func _add_pair(
	labels: Array[String], parts: Array, color: Color, beyond: Array[PackedVector2Array]
) -> void:
	for i: int in [1, 0]:
		var cut: Array[PackedVector3Array] = []
		steps.add_next(func() -> void: _add(labels[i], cut, color))
		var tris: PackedVector3Array = parts[i]
		for at: int in range(0, tris.size(), PIECE):
			steps.add_next(_cut.bind(tris.slice(at, at + PIECE), beyond, cut))


static func _cut(
	tris: PackedVector3Array, beyond: Array[PackedVector2Array], out: Array[PackedVector3Array]
) -> void:
	tris = HousePools.cut(tris)
	out.append(tris if beyond.is_empty() else HarbourMesh.cut_triangles(tris, beyond))


func _add(label: String, cut: Array[PackedVector3Array], color: Color) -> void:
	var tris := PackedVector3Array()
	for part: PackedVector3Array in cut:
		tris.append_array(part)
	counts[label] = tris.size() / 3
	if tris.is_empty():
		return
	var mat := _mats.ground(color) if label.ends_with("Loch") else GroundMats.flat(color)
	SnowLayer.put_on(mat)  # on land, not on the water
	_fresh.append(sheet(label, GroundOpenings.cut(arrays_of(tris)), mat))


func _exchange(parent: Node3D) -> void:
	for n: MeshInstance3D in _shown:
		n.free()
	_shown = _fresh
	_fresh = []
	var used: Array[Material] = []
	for n: MeshInstance3D in _shown:
		parent.add_child(n)
		used.append(n.material_override)
	_mats.keep(used)


## Mesh arrays of the flat triangles [param tris].
static func arrays_of(tris: PackedVector3Array) -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	var normals := PackedVector3Array()
	normals.resize(tris.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays


## One layer named [param label], without shadow.
static func sheet(label: String, arrays: Array, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst
