class_name StreetFurniture
extends Node3D
## Street furniture of the city: one GLB MultiMesh per furniture type per
## quarter rectangle (via PropInstancer.quarter_transforms). The specs
## come from the [StreetFurniturePlanner], the GLB meshes are flattened
## once (GlbFlattener) and cached.

## Extra yaw for GLB furniture: the display side is local -Z (Blender +Y) and faces the
## street — hence a 180° turn per renderer.
const GLB_YAW := PI
## Suffix of the coarse far part of the GLBs. It is a stage inside the near mesh
## ([method MeshLods.with_fern]), never a batch of its own: near and far batches measure
## their view range to quarter centers of different size, so next to the player the
## shifted coarse copy appeared on top of the near model.
const FERN_SUFFIX := "_fern"
## Snow part of the `props` models; the snow here comes from [SnowCapCover].
const SNOW_SUFFIX := "_schnee"
## Share of the usual quarter side: all pieces of a quarter show the stage of the nearest one.
const CELL := 0.5

## Flattened GLB meshes per model ("group/model").
static var _meshes: Dictionary = {}


## Snaps every furniture spec's Y coordinate onto the visible street or terrain surface.
static func snap_to_ground(
	specs: Array[StreetFurniturePlanner.FurnitureSpec], road: RoadHeight
) -> void:
	if road == null:
		return
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		var p := spec.position
		var h := road.height_at(p.x, p.z, p.y)
		if is_nan(h):
			var g := road.ground_at(p.x, p.z)
			h = road.height_at(p.x, p.z, g)
			if is_nan(h):
				h = g
		spec.position.y = h


## Builds the GLB batches from finished specs (city: [GraphFurniturePlanner]). [param named]:
## street plan and objects placed on the map, for the names on the signs.
func build_specs(
	specs: Array[StreetFurniturePlanner.FurnitureSpec],
	spacing: float,
	road: RoadHeight = null,
	named: Array = []
) -> void:
	for child: Node in get_children():
		child.queue_free()
	for job: Callable in jobs(specs, spacing, road, named):
		job.call()


## The same as steps, one per model, for an empty node in the tree.
func jobs(
	specs: Array[StreetFurniturePlanner.FurnitureSpec],
	spacing: float,
	road: RoadHeight = null,
	named: Array = []
) -> Array[Callable]:
	var out: Array[Callable] = [snap_to_ground.bind(specs, road)]
	var by_model := {}  # model -> specs
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		var key := PropModels.street_key(spec.prop, spec.position)
		if not by_model.has(key):
			by_model[key] = [] as Array[StreetFurniturePlanner.FurnitureSpec]
		(by_model[key] as Array[StreetFurniturePlanner.FurnitureSpec]).append(spec)
	for key: String in by_model:
		out.append(_add_model.bind(key, by_model[key], spacing))
	if not named.is_empty():
		out.append(func() -> void: _name_streets(specs, named[0], named[1], road))
	return out


func _add_model(
	key: String, specs: Array[StreetFurniturePlanner.FurnitureSpec], spacing: float
) -> void:
	var transforms: Array[Transform3D] = []
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		transforms.append(_placement(spec.position, spec.facing))
	var title := "Furn_%s" % key.get_slice("/", 1)
	var batch := PropInstancer.quarter_transforms(
		title,
		_mesh(key),
		transforms,
		PropInstancer.EMPTY_COLORS,
		PropInstancer.EMPTY_CUSTOMS,
		spacing * CELL,
		QuarterBatchNode.ROLE_MID
	)
	batch.disable_shadows()
	add_child(batch)
	SnowCapCover.cover_multimesh(batch)
	var prints := StreetPrints.batch(title, key, transforms)
	if prints != null:
		add_child(prints)


## Names on the street name signs: those among [param specs] (already on the ground) and those
## somebody placed on the map ([param placed]).
func _name_streets(
	specs: Array[StreetFurniturePlanner.FurnitureSpec],
	plan: StreetPlanData,
	placed: Array[GlbPlacement],
	road: RoadHeight
) -> void:
	var at: Array[Transform3D] = []
	at.assign(placements_of(specs).get(StreetNameSigns.MODEL, []))
	for p: GlbPlacement in placed:
		if p.group + "/" + p.model == StreetNameSigns.MODEL:
			var x := p.transform
			var ground := road.ground_at(x.origin.x, x.origin.z)
			x.origin.y = ground if not p.on_profile and not is_nan(ground) else x.origin.y
			at.append(x)
	add_child(StreetNameSigns.create(at, plan))


## Model ("group/model", see [method PropModels.street_key]) -> placements of [param specs].
static func placements_of(specs: Array[StreetFurniturePlanner.FurnitureSpec]) -> Dictionary:
	var out: Dictionary = {}
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		var key := PropModels.street_key(spec.prop, spec.position)
		if not out.has(key):
			out[key] = [] as Array[Transform3D]
		(out[key] as Array[Transform3D]).append(_placement(spec.position, spec.facing))
	return out


## Placement of a GLB furniture piece: the display side (local -Z) faces [facing].
static func _placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## The flat mesh of model [param key]; loads its GLB once.
static func _mesh(key: String) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = _load(key)
	return _meshes[key]


## Flattens the GLB of [param key]: near without the coarse part, which becomes a stage of the
## mesh; models without one get theirs from [method MeshLods.auto].
static func _load(key: String) -> ArrayMesh:
	var inst: Node3D = load(BuildingAssets.path(key)).instantiate()
	if key.begins_with("strasse/"):
		FurnitureMeshFix.apply(inst, key.get_file())
	var near := GlbFlattener.flatten(inst, [FERN_SUFFIX, SNOW_SUFFIX], true)
	var out := MeshLods.with_fern(inst, near)
	inst.free()
	return MeshLods.auto(near) if out == near else out
