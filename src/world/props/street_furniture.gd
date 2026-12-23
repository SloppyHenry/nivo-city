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
## Suffix of the coarse far part of the GLBs. It is a stage inside the near mesh
## ([method MeshLods.with_fern]), never a batch of its own: near and far batches measure
## their view range to quarter centers of different size, so next to the player the
## shifted coarse copy appeared on top of the near model.
const FERN_SUFFIX := "_fern"

## Flattened GLB meshes per furniture type.
static var _meshes: Dictionary = {}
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
		batch.disable_shadows()
		add_child(batch)
		SnowCapCover.cover_multimesh(batch)


## Placement of a GLB furniture piece: the display side (local -Z) faces [facing].
static func _placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## The flat mesh of furniture [prop]; loads the GLBs once.
static func _mesh(prop: String) -> ArrayMesh:
	_load()
	return _meshes.get(prop, ArrayMesh.new())


## Flatten all GLB meshes once (near without _fern, far coarse).
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for glb: String in _glb_names():
		var inst: Node3D = load(GLB_DIR + glb + ".glb").instantiate()
		FurnitureMeshFix.apply(inst, glb)
		var fern := PackedStringArray([FERN_SUFFIX])
		_meshes[glb] = MeshLods.with_fern(inst, GlbFlattener.flatten(inst, fern, true))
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
