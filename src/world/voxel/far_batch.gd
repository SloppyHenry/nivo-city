class_name FarBatchNode
extends Node3D
## Far batches per coarse quarter: one [MultiMeshInstance3D] with the coarse
## `_fern` mesh, visible from [begin_m] up to the role's view distance.
## Coarse quarters (8 × 8 block cells), so the far stage costs few draw
## calls. Soft fade-in from [begin_m], no popping.

## Block cells per quarter side.
const CELLS: int = 8
## Time until the view end is recomputed, in seconds.
const REFRESH: float = 0.5
## Blendstrecke an beiden Grenzen in Metern.
const FADE_MARGIN: float = 12.0
## Empty color list for parts without instance color.
const EMPTY_COLORS: Array[Color] = []
## Empty data list for parts without instance data.
const EMPTY_CUSTOMS: Array[Color] = []

## The batch is visible from this distance (lod_json.fern_ab_m).
var begin_m: float = 20.0
## Role by table column (like QuarterBatchNode).
var _role: int = QuarterBatchNode.ROLE_MID
## View end override (0 = the role's table value); caps e.g. small clutter.
var end_override: float = 0.0
## Time since the view ends were last recomputed.
var _time: float = 0.0
## Microseconds of the last build step in _process (profiling only).
var build_usec_last: int = 0
## Microseconds of the longest build step in _process (profiling only).
var build_usec_max: int = 0


## Builds a far batch from [transforms] with the coarse [mesh].
static func build(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	spacing: float,
	begin_m: float,
	role: int,
	end_override: float = 0.0
) -> FarBatchNode:
	var node := FarBatchNode.new()
	node.name = node_name
	node.begin_m = begin_m
	node._role = role
	node.end_override = end_override
	var cell: float = spacing * CELLS
	var groups := _groups(transforms, cell)
	var keys: Array = groups.keys()
	keys.sort()
	for key: Vector2i in keys:
		node.add_child(_quarter_mesh(mesh, groups[key], transforms, key, node))
	return node


## The index lists per coarse quarter over [transforms]; the quarter center is the key.
static func _groups(transforms: Array[Transform3D], cell: float) -> Dictionary:
	var result := Dictionary()
	for i: int in transforms.size():
		var origin: Vector3 = transforms[i].origin
		var key := Vector2i(int(floorf(origin.x / cell)), int(floorf(origin.z / cell)))
		if not result.has(key):
			result[key] = []
		result[key].append(i)
	return result


## A MultiMeshInstance3D for one coarse quarter: visible from [begin_m].
static func _quarter_mesh(
	mesh: Mesh, indices: Array, transforms: Array[Transform3D], key: Vector2i, node: FarBatchNode
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = indices.size()
	for slot: int in indices.size():
		mm.set_instance_transform(slot, transforms[indices[slot]])
	var inst := MultiMeshInstance3D.new()
	inst.name = "Far%d_%d" % [key.x, key.y]
	inst.multimesh = mm
	inst.visibility_range_begin = node.begin_m
	inst.visibility_range_begin_margin = FADE_MARGIN
	inst.visibility_range_end = end_for(node._role, node.end_override)
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## The view end of the set view stage, capped to [end_override] if needed.
static func end_for(role: int, end_override: float) -> float:
	var end := ViewRanges.end(Settings.data.graphics.view_distance, role)
	if end_override > 0.0:
		end = minf(end, end_override)
	return end


## Das Sichtende dieses Batches.
func _end_for() -> float:
	return end_for(_role, end_override)


## The whole far batch casts no shadow (coarse stage).
func disable_shadows() -> void:
	for child: Node in get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Every 0.5 seconds resets the view ends per quarter according to the view stage.
func _process(delta: float) -> void:
	_time += delta
	if _time < REFRESH:
		return
	_time = 0.0
	var t0 := Time.get_ticks_usec()
	var end: float = _end_for()
	for child: Node in get_children():
		(child as GeometryInstance3D).visibility_range_end = end
	_record_build(Time.get_ticks_usec() - t0)


## Records [usec] as the last and possibly longest build step.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)
