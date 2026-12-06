class_name QuarterBatchNode
extends Node3D
## City batches per quarter: one [MultiMeshInstance3D] per quarter rectangle of 4 ×
## 4 block cells. The view end of every quarter follows the view stage table
## of [method ViewRanges.end]; far quarters give up entirely. Empty quarters
## aren't created.

## Block cells per quarter side.
const CELLS: int = 4
## Block spacing of the default map in meters; the quarter width is 4 × that.
const DEFAULT_SPACING: float = 44.0
## Time until the view end is recomputed, in seconds.
const REFRESH: float = 0.5
## Blendstrecke am Sichtende in Metern.
const FADE_MARGIN: float = 60.0
## Empty color list for parts without instance color.
const EMPTY_COLORS: Array[Color] = []
## Empty data list for parts without instance data.
const EMPTY_CUSTOMS: Array[Color] = []
## Role "near (everything)" of the table: column 0 of [method ViewRanges.end].
const ROLE_NEAR: int = 0
## Role "medium (large things only)" of the table: column 1.
const ROLE_MID: int = 1
## Role "far (light points only)" of the table: column 2.
const ROLE_GLOW: int = 2

## Role of this batch by table column.
var _role: int = ROLE_MID
## View end override (0 = the role's table value); caps e.g. small clutter
## at 30 m or the near tree at its fern_ab_m.
var end_override: float = 0.0
## Blendstrecke am Sichtende in Metern.
var fade_margin: float = FADE_MARGIN
## Time since the view ends were last recomputed.
var _time: float = 0.0
## Microseconds of the last build step in _process (profiling only).
var build_usec_last: int = 0
## Microseconds of the longest build step in _process (profiling only).
var build_usec_max: int = 0


## Builds a batch node from [transforms]; [colors] and [customs] stay empty
## or same index as [transforms]. [spacing] is the map's block spacing,
## [role] picks the table column of the view end.
static func build(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	material: Material,
	spacing: float,
	role: int
) -> QuarterBatchNode:
	var node := QuarterBatchNode.new()
	node.name = node_name
	node._role = role
	var cell: float = spacing * CELLS
	var groups := _groups(transforms, spacing)
	var keys: Array = groups.keys()
	keys.sort()
	for key: Vector2i in keys:
		var indices: Array = groups[key]
		var inst := _quarter_mesh(mesh, indices, transforms, colors, customs, material, key, role)
		node.add_child(inst)
	return node


## The index lists per quarter over [transforms]; the quarter center is the key.
static func _groups(transforms: Array[Transform3D], spacing: float) -> Dictionary:
	var result := Dictionary()
	var cell: float = spacing * CELLS
	for i: int in transforms.size():
		var origin: Vector3 = transforms[i].origin
		var key := Vector2i(int(floorf(origin.x / cell)), int(floorf(origin.z / cell)))
		if not result.has(key):
			result[key] = []
		result[key].append(i)
	return result


## A batch for one quarter: the instances of [indices] in list order.
static func _quarter_mesh(
	mesh: Mesh,
	indices: Array,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	material: Material,
	key: Vector2i,
	role: int
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = indices.size()
	for slot: int in indices.size():
		var i: int = indices[slot]
		mm.set_instance_transform(slot, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(slot, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(slot, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = "Quarter%d_%d" % [key.x, key.y]
	inst.multimesh = mm
	inst.material_override = material
	inst.visibility_range_end = end_for(role, 0.0)
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## The view end of the set view stage for [role], capped to
## [end_override] (> 0); static for the build, instanced with members.
static func end_for(role: int, end_override: float) -> float:
	var end := ViewRanges.end(Settings.data.graphics.view_distance, role)
	if end_override > 0.0:
		end = minf(end, end_override)
	return end


## Das Sichtende dieses Batches.
func _end_for(role: int) -> float:
	return end_for(role, end_override)


## The whole batch casts no shadow; for additive ground spots.
func disable_shadows() -> void:
	for child: Node in get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Every 0.5 seconds resets the view end per quarter according to the view stage.
func _process(delta: float) -> void:
	_time += delta
	if _time < REFRESH:
		return
	_time = 0.0
	var t0 := Time.get_ticks_usec()
	var end: float = _end_for(_role)
	for child: Node in get_children():
		var gi := child as GeometryInstance3D
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = fade_margin
	_record_build(Time.get_ticks_usec() - t0)


## Records [usec] as the last and possibly longest build step.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)
