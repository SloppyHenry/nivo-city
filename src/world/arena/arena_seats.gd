class_name ArenaSeats
extends Node3D
## The seats of the stands: a few blocks side by side, one MultiMesh per block and kind, with
## the coarse stage for the blocks further away. Without collision: one sits down at the
## places of the list ([ArenaPlaces]).

const BLOCKS := 8
## The near stage is drawn while the middle of a block is closer than this (m).
const NEAR := 26.0
## Middle of the floor, around which the stands lie (x, z).
const MIDDLE := Vector2(0.0, -2.0)

var _waiting: Dictionary[String, Array] = {}


## The seats of [param groups] ([member ArenaFurnishing.seats]); they load in the background.
static func create(groups: Array[Dictionary]) -> ArenaSeats:
	var out := ArenaSeats.new()
	out.name = "Sitze"
	out._waiting = blocks(groups)
	for part: String in out._waiting.keys():
		if InteriorPiece.exists(part):
			ResourceLoader.load_threaded_request(InteriorPiece.path(part))
		else:
			push_warning("Möbel fehlt im Spiel: %s" % part)
			out._waiting.erase(part)
	return out


## The places of each kind of seat in [constant BLOCKS] blocks, from one end of the stands
## around to the other: {part: [Array[Transform3D], …]}.
static func blocks(groups: Array[Dictionary]) -> Dictionary[String, Array]:
	var all: Array[Dictionary] = []
	for g: Dictionary in groups:
		for xf: Transform3D in g["xfs"]:
			var from := Vector2(xf.origin.x, xf.origin.z) - MIDDLE
			# 0 at the stage, so the row runs from one side of it to the other.
			var around := fposmod(from.angle() - PI / 2.0, TAU)
			all.append({"teil": g["teil"], "um": around, "xf": xf})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["um"] < b["um"])
	var out: Dictionary[String, Array] = {}
	for i: int in all.size():
		var part := str(all[i]["teil"])
		if not out.has(part):
			out[part] = range(BLOCKS).map(func(_n: int) -> Array: return [])
		out[part][i * BLOCKS / all.size()].append(all[i]["xf"])
	return out


func _process(_delta: float) -> void:
	for part: String in _waiting.keys():
		var file := InteriorPiece.path(part)
		var state := ResourceLoader.load_threaded_get_status(file)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var piece := ResourceLoader.load_threaded_get(file) as InteriorPiece
		if piece != null:
			_put(piece, _waiting[part])
		_waiting.erase(part)
	set_process(not _waiting.is_empty())


func _put(piece: InteriorPiece, places: Array) -> void:
	for xfs: Array in places:
		if xfs.is_empty():
			continue
		var ends := NEAR if piece.far != null else 0.0
		if piece.near != null:
			_mesh(piece.near, InteriorPiece.material(), xfs, 0.0, ends)
		for i: int in piece.extras.size():
			_mesh(piece.extras[i], piece.extra_material(i, ""), xfs, 0.0, ends)
		if piece.far != null:
			_mesh(piece.far, InteriorPiece.material(), xfs, ends, 0.0)


func _mesh(mesh: ArrayMesh, look: Material, xfs: Array, from: float, to: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = from
	node.visibility_range_end = to
	add_child(node)
