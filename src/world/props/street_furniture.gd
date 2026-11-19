class_name StreetFurniture
extends Node3D
## Straßenmöbel der Stadt (A1.3): je Möbeltyp ein GLB-MultiMesh je
## Viertelrechteck (über PropInstancer.quarter_transforms). Die Baupläne
## kommen vom [StreetFurniturePlanner], die GLB-Meshes werden einmalig
## flach gezeichnet (GlbFlattener) und gecacht.

## Ordner der Straßenmöbel-GLBs.
const GLB_DIR := "res://assets/models/strasse/"
## Zusatz-Yaw für GLB-Möbel: Schauseite lokal -Z (Blender +Y), zeigen zur
## Straße — darum eine 180°-Drehung je Renderer (A1.3).
const GLB_YAW := PI
## Suffix des groben Fern-Meshes (B16); im Nah-Mesh ausgeblendet.
const FERN_SUFFIX := "_fern"
## Vorgabe für fern_ab_m ohne lod_json (0 = keine Fern-Stufe).
const DEFAULT_FERN_AB: float = 0.0
## Mindest-Fernschwelle für Möbel: erst ab 60 m wechseln, sonst sind die groben
## Fern-Meshes im Band 20–60 m sichtbar (Look ±5 %).
const FURN_FAR_AB_MIN: float = 60.0

## Flach gezeichnete GLB-Meshes je Möbeltyp.
static var _meshes: Dictionary = {}
## Grobe Fern-Meshes je Möbeltyp (B16).
static var _meshes_far: Dictionary = {}
## Fern-Entfernung je Möbeltyp aus lod_json.
static var _fern_ab: Dictionary = {}
static var _loaded := false


## Baut alle Möbel aus dem Straßennetz, Gehweg-Graph, Laternen- und
## Ampel-Layout; [rng] steuert die deterministische Verteilung.
func build(
	network: RoadNetwork,
	graph: SidewalkGraph,
	lamp_layout: LampLayout,
	traffic_layout: TrafficLayout,
	rng: RandomNumberGenerator
) -> void:
	var lights: Array[Vector3] = []
	lights.append_array(traffic_layout.vehicle_positions)
	lights.append_array(traffic_layout.ped_positions)
	var specs := StreetFurniturePlanner.plan(network, graph, lamp_layout.positions, lights, rng)
	build_specs(specs, network.config.block_spacing)


## Baut die GLB-Batches aus fertigen Bauplänen (neue Stadt: [GraphFurniturePlanner]).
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


## Fern-Stufe (B16): grobes `_fern`-Mesh ab [far_ab] bis Mittel.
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


## Platzierung eines GLB-Möbels: die Schauseite (lokal -Z) zeigt auf [facing].
static func _placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## Das flache Mesh des Möbels [prop]; lädt die GLBs einmalig.
static func _mesh(prop: String) -> ArrayMesh:
	_load()
	return _meshes.get(prop, ArrayMesh.new())


## Das grobe Fern-Mesh des Möbels [prop] (B16); leer ohne `_fern`-Teil.
static func _mesh_far(prop: String) -> ArrayMesh:
	_load()
	return _meshes_far.get(prop, ArrayMesh.new())


## Ab dieser Entfernung gilt die Fern-Stufe: lod_json.fern_ab_m, mindestens
## [FURN_FAR_AB_MIN] (B16 + Look-Regel ±5 %).
static func fern_ab(prop: String) -> float:
	_load()
	return maxf(float(_fern_ab.get(prop, DEFAULT_FERN_AB)), FURN_FAR_AB_MIN)


## Alle GLB-Meshes einmalig flach zeichnen (nah ohne _fern, fern grob).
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


## Alle Möbeltypen, die der Planner vergeben kann.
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
