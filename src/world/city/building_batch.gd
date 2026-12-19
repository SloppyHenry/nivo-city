class_name BuildingBatch
extends RefCounted
## One stack of city buildings (model and cell) as MultiMeshes: near or far half,
## for the near half a shadow-only copy of the far mesh and, if the model has one,
## its hand-built mid stage ([method BuildingAssets.mid_mesh]) between near and far.

const FERN := "_fern"
const MITTE := "_mitte"
const SCHATTEN := "_schatten"
const DREHTUER := "_drehtuer"
const TUEREN := "_tueren"
const SCHNEE := "_schnee"
## Plant groups: how far their stack is drawn at all (m, beyond the cell spread); shadows of
## plants end at [constant PLANT_SHADOW]. A map filled with the growth brush stays cheap.
const PLANT_END := {"baeume": 1100.0, "buesche": 450.0, "blumen": 260.0, "gras": 260.0}
const PLANT_SHADOW := 220.0


## Node names of all parts of a stack labelled [param label] (build mode removes them).
static func names(label: String) -> PackedStringArray:
	return [label, label + FERN, label + SCHATTEN, label + MITTE, label + DREHTUER, label + TUEREN]


## Adds the near ([param far] false) or far half of [param batch] ("group/model@zx,zz")
## under [param city] and registers it with [param lod].
static func add(
	city: Node3D, lod: LodSwitch, batch: String, xfs: Array[Transform3D], far: bool
) -> void:
	var key := batch.get_slice("@", 0)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	var c := LodSwitch.center_of(xfs)  # near while its closest instance is within ab
	var spread := LodSwitch.radius_of(xfs, c)
	var limit := BuildingAssets.fern_ab(key) + spread
	var end := float(PLANT_END.get(key.get_slice("/", 0), 0.0))
	if far:
		var f := _add(city, label + FERN, BuildingAssets.far_mesh(key), xfs)
		_end(f, end, spread)
		lod.add(f, c, limit, true)
		return
	var near := BuildingAssets.near_mesh(key)
	var inst := _add(city, label, near, xfs)
	# Snow caps ride along with the near stage (same instances, same LOD).
	SnowCaps.request(
		near,
		func(caps: ArrayMesh) -> void:
			if is_instance_valid(inst):
				_add(inst, label + SCHNEE, caps, xfs)
	)
	# The coarse far stage casts the shadows, without near/far switching
	var shade := _add(city, label + SCHATTEN, BuildingAssets.far_mesh(key), xfs)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_end(shade, minf(end, PLANT_SHADOW), spread)
	var mid := BuildingAssets.mid_mesh(key)
	var inner := BuildingAssets.mitte_ab(key) + spread
	if mid != null and inner < limit:
		lod.add_band(_add(city, label + MITTE, mid, xfs), c, inner, limit)
		limit = inner
	lod.add(inst, c, limit, false)
	_add_doors(city, label + DREHTUER, key, xfs)
	_add_leaves(city, label + TUEREN, key, xfs)


## Sliding entrance door leaves of the stack (only for models that have them).
static func _add_leaves(city: Node3D, name: String, key: String, xfs: Array[Transform3D]) -> void:
	if EntranceDoors.parts(key).is_empty():
		return
	var leaves := EntranceDoors.new()
	leaves.name = name
	city.add_child(leaves)
	leaves.add_for(key, xfs)


## Revolving door wings of the stack (only for models that have one).
static func _add_doors(city: Node3D, name: String, key: String, xfs: Array[Transform3D]) -> void:
	if RevolvingDoors.parts(key) == null:
		return
	var doors := RevolvingDoors.new()
	doors.name = name
	city.add_child(doors)
	doors.add_for(key, xfs)


static func _add(
	city: Node3D, label: String, mesh: Mesh, xfs: Array[Transform3D]
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	mm.set_meta(InteriorCityShell.META_XFS, xfs)  # read back from the GPU costs up to 19 ms
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(inst)
	return inst


## Plants only: [param inst] is hidden beyond [param end] m (+ [param spread]); 0 = no limit.
static func _end(inst: GeometryInstance3D, end: float, spread: float) -> void:
	if end > 0.0:
		inst.visibility_range_end = end + spread
		inst.visibility_range_end_margin = 20.0
