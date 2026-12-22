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
const PLANT_END := {"baeume": 1100.0, "buesche": 450.0, "blumen": 260.0, "gras": 260.0}
## Edge length (m) of the plant tiles; stacks of plants are keyed by these tiles.
const PLANT_TILE := 240.0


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
					SnowCapSwitch.add(cap)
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


static func _add_plant(city: Node3D, label: String, key: String, xfs: Array[Transform3D]) -> void:
	var c := LodSwitch.center_of(xfs)
	var spread := LodSwitch.radius_of(xfs, c)
	var switch := BuildingAssets.fern_ab(key) + spread * 0.5
	var end := float(PLANT_END[key.get_slice("/", 0)]) + spread
	var mesh := BuildingAssets.near_mesh(key)
	var near := _add(city, label, mesh, xfs)
	_range(near, 0.0, minf(switch, end))
	# Snow cushions on the crown tiers, shown with the near stage.
	SnowCaps.request(
		mesh,
		func(caps: ArrayMesh) -> void:
			if caps != null and is_instance_valid(near):
				var cap := _add(near, label + SCHNEE, caps, xfs)
				_range(cap, 0.0, minf(switch, end))
				SnowCapSwitch.add(cap),
		SnowCaps.PLANT
	)
	if switch < end:
		_range(_add(city, label + FERN, BuildingAssets.far_mesh(key), xfs), switch, end)


static func _range(inst: GeometryInstance3D, begin: float, end: float) -> void:
	inst.visibility_range_begin = begin
	inst.visibility_range_end = end
	inst.visibility_range_end_margin = 20.0
	inst.visibility_range_begin_margin = 20.0 if begin > 0.0 else 0.0
