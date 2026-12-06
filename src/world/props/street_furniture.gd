class_name StreetFurniture
extends Node3D
## Street furniture of the city: one GLB MultiMesh per furniture type per
## quarter rectangle (via PropInstancer.quarter_transforms). The specs
## come from the [StreetFurniturePlanner], the GLB meshes are flattened
## once (GlbFlattener) and cached.

## Folder of the street furniture GLBs.
const GLB_DIR := "res://assets/models/strasse/"
## Extra yaw for GLB furniture: the display side is local -Z (Blender +Y) and faces the
## street — hence a 180° turn per renderer.
const GLB_YAW := PI
## Suffix of the coarse far mesh; hidden in the near mesh.
const FERN_SUFFIX := "_fern"
## Default for fern_ab_m without lod_json (0 = no far stage).
const DEFAULT_FERN_AB: float = 0.0
## Minimum far threshold for furniture: switch only from 60 m, otherwise the coarse
## far meshes are visible in the 20–60 m band (keeps the look within ±5 %).
const FURN_FAR_AB_MIN: float = 60.0

## Flattened GLB meshes per furniture type.
static var _meshes: Dictionary = {}
## Coarse far meshes per furniture type.
static var _meshes_far: Dictionary = {}
## Far distance per furniture type from lod_json.
static var _fern_ab: Dictionary = {}
static var _loaded := false


## Builds the GLB batches from finished specs (city: [GraphFurniturePlanner]).
func build_specs(specs: Array[StreetFurniturePlanner.FurnitureSpec], spacing: float) -> void:
	for child: Node in get_children():
		child.queue_free()
	var by_prop: Dictionary = {}
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		if not by_prop.has(spec.prop):
			by_prop[spec.prop] = [] as Array[Transform3D]
		(by_prop[spec.prop] as Array[Transform3D]).append(_placement(spec.position, spec.facing))
	for prop: String in by_prop:
		var transforms: Array[Transform3D] = by_prop[prop]
		var batch := PropInstancer.quarter_transforms(
			"Furn_%s" % prop,
			_mesh(prop),
			transforms,
			PropInstancer.EMPTY_COLORS,
			PropInstancer.EMPTY_CUSTOMS,
			spacing,
			QuarterBatchNode.ROLE_MID
		)
		var far_ab: float = fern_ab(prop)
		if far_ab > 0.0:
			batch.end_override = far_ab
		batch.disable_shadows()
		add_child(batch)
		_add_far(prop, transforms, far_ab, spacing)


## Far stage: coarse `_fern` mesh from [far_ab] to medium.
func _add_far(prop: String, transforms: Array[Transform3D], far_ab: float, spacing: float) -> void:
	if far_ab <= 0.0:
		return
	var far_mesh := _mesh_far(prop)
	if far_mesh.get_surface_count() == 0:
		return
	var far := PropInstancer.far_transforms(
		"FurnFar_%s" % prop, far_mesh, transforms, spacing, far_ab, QuarterBatchNode.ROLE_MID
	)
	far.disable_shadows()
	add_child(far)


## Placement of a GLB furniture piece: the display side (local -Z) faces [facing].
static func _placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## The flat mesh of furniture [prop]; loads the GLBs once.
static func _mesh(prop: String) -> ArrayMesh:
	_load()
	return _meshes.get(prop, ArrayMesh.new())


## The coarse far mesh of furniture [prop]; empty without a `_fern` part.
static func _mesh_far(prop: String) -> ArrayMesh:
	_load()
	return _meshes_far.get(prop, ArrayMesh.new())


## The far stage applies from this distance: lod_json.fern_ab_m, at least
## [FURN_FAR_AB_MIN] (keeps the look within ±5 %).
static func fern_ab(prop: String) -> float:
	_load()
	return maxf(float(_fern_ab.get(prop, DEFAULT_FERN_AB)), FURN_FAR_AB_MIN)


## Flatten all GLB meshes once (near without _fern, far coarse).
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for glb: String in _glb_names():
		var inst: Node3D = load(GLB_DIR + glb + ".glb").instantiate()
		var fern := PackedStringArray([FERN_SUFFIX])
		_meshes[glb] = GlbFlattener.flatten(inst, fern, true)
		_meshes_far[glb] = GlbFlattener.flatten_suffix(inst, FERN_SUFFIX)
		_fern_ab[glb] = float(GlbMeta.lod(inst).get("fern_ab_m", DEFAULT_FERN_AB))
		inst.free()


## All furniture types the planner can assign.
static func _glb_names() -> PackedStringArray:
	return [
		"parkbank",
		"muelleimer",
		"hydrant",
		"poller",
		"fahrradstaender",
		"parkautomat",
		"schild_stop",
		"schild_tempo30",
		"schild_vorfahrt",
		"schild_parken",
		"strassenschild",
		"bushaltestelle",
		"telefonzelle",
		"litfasssaeule",
		"ladesaeule",
	]
