class_name TrafficLightAssets
extends RefCounted
## GLB housings and lamp offsets of the traffic lights: the housing is
## GlbFlattener.flatten(ampel) without the switchable light parts; the lamp
## positions come from part_transform of the licht_* parts (relative to the root).
## Mounting rule of the vehicle light: origin at the pole base, arm along +X
## (over the incoming roadway), display side -Z. Older models are reshaped by
## [TrafficLightLegacyBoom].
## Pure: loads the GLBs once and caches mesh + offsets.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const PED := "res://assets/models/strasse/fussgaengerampel.glb"
## Vehicle light: housing without any light parts and push buttons.
const VEHICLE_SKIP: PackedStringArray = [
	"licht_rot",
	"licht_gelb",
	"licht_gruen",
	"licht2_rot",
	"licht2_gelb",
	"licht2_gruen",
	"taster",
	"_fern",
]
## Pedestrian light: housing without the two light parts (the push button stays).
const PED_SKIP: PackedStringArray = ["licht_steh", "licht_geh", "_fern"]
## Lamp parts per type, in the order red, yellow, green or stop, walk.
const VEHICLE_LAMPS: PackedStringArray = ["licht_rot", "licht_gelb", "licht_gruen"]
const PED_LAMPS: PackedStringArray = ["licht_steh", "licht_geh"]

## Extra yaw for GLB housings: their display side is local -Z (Blender +Y),
## our boxes face +Z — hence a 180° turn per renderer.
const GLB_YAW := PI

static var _housing: Dictionary = {}
static var _lamp_offsets: Dictionary = {}
static var _loaded := false


## The flat housing mesh of the type ("vehicle"/"ped"); materials per surface.
static func housing_mesh(kind: String) -> ArrayMesh:
	_load()
	return _housing.get(kind, ArrayMesh.new())


## The type's lamp offsets relative to the GLB root, same index as the lamps.
static func lamp_offsets(kind: String) -> Array[Vector3]:
	_load()
	return _lamp_offsets.get(kind, [])


## Load the GLBs once, flatten the housings, read the lamp offsets.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_cache("vehicle", AMPEL, VEHICLE_SKIP, VEHICLE_LAMPS)
	_cache("ped", PED, PED_SKIP, PED_LAMPS)


## Placement of a GLB housing: the display side (local -Z) faces [facing].
static func glb_placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## Quarter batch for GLB housings (one undivided MultiMesh drew
## all traffic lights all the time — 5.6 M primitives per frame): one MultiMesh per
## quarter rectangle, the view end follows the view stage table.
static func housing_quarters(
	node_name: String, mesh: Mesh, transforms: Array[Transform3D], spacing: float
) -> QuarterBatchNode:
	return QuarterBatchNode.build(
		node_name,
		mesh,
		transforms,
		QuarterBatchNode.EMPTY_COLORS,
		QuarterBatchNode.EMPTY_CUSTOMS,
		null,
		spacing,
		QuarterBatchNode.ROLE_MID
	)


## Cache one type: flat housing and lamp offsets from part_transform.
static func _cache(
	kind: String, glb: String, skip: PackedStringArray, lamps: PackedStringArray
) -> void:
	var inst: Node3D = load(glb).instantiate()
	var near := GlbFlattener.flatten(inst, skip, true)
	var coarse := GlbFlattener.flatten_suffix(inst, MeshLods.FERN, true)
	var voxel := float(GlbMeta.lod(inst).get("voxel_fern_m", 0.0))
	var offsets: Array[Vector3] = []
	for suffix: String in lamps:
		offsets.append(GlbFlattener.part_transform(inst, suffix).origin)
	_lamp_offsets[kind] = offsets
	if kind == "vehicle" and TrafficLightLegacyBoom.needed(inst):
		near = TrafficLightLegacyBoom.adapt_mesh(near)
		coarse = TrafficLightLegacyBoom.adapt_mesh(coarse)
		_adapt_lamps(kind)
	_housing[kind] = MeshLods.combine(near, coarse, voxel)
	inst.free()


## Moves the lamps of the old model to the mounting rule; the vehicle lamps all sit at
## the head at the end of the arm.
static func _adapt_lamps(kind: String) -> void:
	var moved: Array[Vector3] = []
	for v: Vector3 in _lamp_offsets[kind]:
		moved.append(TrafficLightLegacyBoom.move(v, TrafficLightLegacyBoom.Part.HEAD))
	_lamp_offsets[kind] = moved
