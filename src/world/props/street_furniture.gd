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

## Flach gezeichnete GLB-Meshes je Möbeltyp.
static var _meshes: Dictionary = {}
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
	for child: Node in get_children():
		child.queue_free()
	var lights: Array[Vector3] = []
	lights.append_array(traffic_layout.vehicle_positions)
	lights.append_array(traffic_layout.ped_positions)
	var specs := StreetFurniturePlanner.plan(network, graph, lamp_layout.positions, lights, rng)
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
			network.config.block_spacing,
			QuarterBatchNode.ROLE_MID
		)
		batch.disable_shadows()
		add_child(batch)


## Platzierung eines GLB-Möbels: die Schauseite (lokal -Z) zeigt auf [facing].
static func _placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## Das flache Mesh des Möbels [prop]; lädt die GLBs einmalig.
static func _mesh(prop: String) -> ArrayMesh:
	_load()
	return _meshes.get(prop, ArrayMesh.new())


## Alle GLB-Meshes einmalig flach zeichnen.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for glb: String in _glb_names():
		var inst: Node3D = load(GLB_DIR + glb + ".glb").instantiate()
		_meshes[glb] = GlbFlattener.flatten(inst, PackedStringArray(), true)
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
