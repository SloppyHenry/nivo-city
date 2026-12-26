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
## Plant groups: per tile and model ([constant PLANT_TILE] m) a near and a far MultiMesh, no
## shadow or mid node, snow cushions ([SnowCaps]) on the near stage; drawn up to this
## distance (m, plus the tile spread).
const PLANT_END := {
	"baeume": 1100.0, "buesche": 450.0, "pflanzen": 450.0, "blumen": 260.0, "gras": 260.0
}
## Edge length (m) of the plant tiles; stacks of plants are keyed by these tiles.
const PLANT_TILE := 240.0
## Closer than this (m) no plant shows its far stage, wherever it stands in its tile.
const PLANT_NEAR := 30.0
## Hysteresis (m) of the visibility ranges, so that nothing flickers at the border.
const RANGE_MARGIN := 20.0
## Edge length (m) of the parts of a tile's near stage.
const PLANT_PART := 80.0


## Node names of all parts of a stack labelled [param label] (build mode removes them).
static func names(label: String) -> PackedStringArray:
	return [
		label,
		label + FERN,
		label + SCHATTEN,
		label + MITTE,
		label + DREHTUER,
		label + TUEREN,
		label + StreetPrints.SUFFIX,
		label + HouseOccluder.SUFFIX
	]


## Adds the near ([param far] false) or far half of [param batch] ("group/model@zx,zz")
## under [param city] and registers it with [param lod].
static func add(
	city: Node3D, lod: LodSwitch, batch: String, xfs: Array[Transform3D], far: bool
) -> void:
	var key := batch.get_slice("@", 0)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	if is_plant(key):
		if not far:
			_add_plant(city, label, key, xfs)
		return
	var c := LodSwitch.center_of(xfs)  # near while its closest instance is within ab
	var spread := LodSwitch.radius_of(xfs, c)
	var limit := BuildingAssets.fern_ab(key) + spread
	if far:
		lod.add(_add(city, label + FERN, BuildingAssets.far_mesh(key), xfs), c, limit, true)
		return
	var near := BuildingAssets.near_mesh(key)
	var inst := _add(city, label, near, xfs)
	if not Engine.is_editor_hint():
		# Snow caps ride along with the near stage (same instances, same LOD).
		SnowCaps.request(
			near,
			func(caps: ArrayMesh) -> void:
				if caps != null and is_instance_valid(inst):
					var cap := _add(inst, label + SCHNEE, caps, xfs)
					InteriorCityShell.follow(inst.multimesh, cap.multimesh)
					SnowCapSwitch.add(cap),
			SnowCaps.BUILDING,
			inst
		)
	# The coarse far stage casts the shadows, without near/far switching
	var shade := _add(city, label + SCHATTEN, BuildingAssets.far_mesh(key), xfs)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var mid := BuildingAssets.mid_mesh(key)
	var inner := BuildingAssets.mitte_ab(key) + spread
	if mid != null and inner < limit:
		lod.add_band(_add(city, label + MITTE, mid, xfs), c, inner, limit)
		limit = inner
	lod.add(inst, c, limit, false)
	if not Engine.is_editor_hint():
		_add_doors(city, label + DREHTUER, key, xfs)
		_add_leaves(city, label + TUEREN, key, xfs)
		var prints := StreetPrints.batch(label, key, xfs)
		if prints != null:
			city.add_child(prints)
		# Through the open gate of a station one looks into the hall.
		var solid := StationCars.gate_names(key).is_empty()
		var occluder := HouseOccluder.of(label, key, xfs) if solid else null
		if occluder != null:
			city.add_child(occluder)


## Sliding entrance door leaves of the stack (only for models that have them).
static func _add_leaves(city: Node3D, name: String, key: String, xfs: Array[Transform3D]) -> void:
	if EntranceDoors.parts(key).is_empty():
		return
	var leaves := EntranceDoors.new()
	leaves.name = name
	city.add_child(leaves)
	leaves.add_for(key, xfs)
	leaves.watched_by(DoorWatch.of(city))


## Revolving door wings of the stack (only for models that have one).
static func _add_doors(city: Node3D, name: String, key: String, xfs: Array[Transform3D]) -> void:
	if RevolvingDoors.parts(key) == null:
		return
	var doors := RevolvingDoors.new()
	doors.name = name
	city.add_child(doors)
	doors.add_for(key, xfs)
	doors.watched_by(DoorWatch.of(city))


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


## True for models of the plant groups (stacked per tile, see [constant PLANT_TILE]).
static func is_plant(key: String) -> bool:
	return PLANT_END.has(key.get_slice("/", 0))


## Stack key "group/model@x,z" of [param p]: its cell of [param cell] m, plants their plant tile.
static func batch_key(p: GlbPlacement, cell: float) -> String:
	var o := p.transform.origin
	var c := Vector2i(floori(o.x / cell), floori(o.z / cell))
	if is_plant(p.group + "/"):
		c = plant_tile(o)
	return "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]


## Tile of a plant at [param p] (xz).
static func plant_tile(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / PLANT_TILE), floori(p.z / PLANT_TILE))


## Plants of one tile: the far stage as a whole, the near stage in parts of [constant PLANT_PART]
## m, so only plants close to the camera draw all their triangles ([MeshLods] goes by the
## distance to the whole MultiMesh). The parts show exactly while the far stage is hidden.
static func _add_plant(city: Node3D, label: String, key: String, xfs: Array[Transform3D]) -> void:
	var c := LodSwitch.center_of(xfs)
	var spread := LodSwitch.radius_of(xfs, c)
	var ab := BuildingAssets.fern_ab(key)
	# Distances count from the tile's middle, and coming closer the far stage goes only
	# RANGE_MARGIN later: a plant at the tile's edge is near up to PLANT_NEAR all the same.
	var switch := maxf(ab + spread * 0.5, spread + minf(ab, PLANT_NEAR) + RANGE_MARGIN)
	var end := float(PLANT_END[key.get_slice("/", 0)]) + spread
	var far: MultiMeshInstance3D = null
	if switch < end:
		far = _add(city, label + FERN, BuildingAssets.far_mesh(key), xfs)
		_range(far, switch, end)
	var holder := Node3D.new()
	holder.name = label
	city.add_child(holder)
	var parts := {}
	for x: Transform3D in xfs:
		var at := Vector2i(floori(x.origin.x / PLANT_PART), floori(x.origin.z / PLANT_PART))
		(parts.get_or_add(at, [] as Array[Transform3D]) as Array[Transform3D]).append(x)
	for at: Vector2i in parts:
		_add_plant_part(holder, far, key, parts[at], end)


static func _add_plant_part(
	holder: Node3D, far: MultiMeshInstance3D, key: String, xfs: Array[Transform3D], end: float
) -> void:
	var mesh := BuildingAssets.near_mesh(key)
	var near := _add(holder, "Teil", mesh, xfs)
	_until(near, far, end)
	# Snow cushions on the crown tiers, shown with the near stage.
	SnowCaps.request(
		mesh,
		func(caps: ArrayMesh) -> void:
			if caps != null and is_instance_valid(near):
				var cap := _add(near, "Teil" + SCHNEE, caps, xfs)
				_until(cap, far, end)
				SnowCapSwitch.add(cap),
		SnowCaps.PLANT,
		near
	)


## Shows [param inst] while [param far] is too close to be drawn; without one up to [param end].
static func _until(inst: GeometryInstance3D, far: GeometryInstance3D, end: float) -> void:
	if far == null:
		_range(inst, 0.0, end)
	elif is_instance_valid(far):
		inst.visibility_parent = inst.get_path_to(far)


static func _range(inst: GeometryInstance3D, begin: float, end: float) -> void:
	inst.visibility_range_begin = begin
	inst.visibility_range_end = end
	inst.visibility_range_end_margin = RANGE_MARGIN
	inst.visibility_range_begin_margin = RANGE_MARGIN if begin > 0.0 else 0.0
