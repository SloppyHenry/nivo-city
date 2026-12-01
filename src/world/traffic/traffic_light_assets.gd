class_name TrafficLightAssets
extends RefCounted
## GLB-Gehäuse und Lampen-Offsets der Ampeln (A1.1): das Gehäuse ist
## GlbFlattener.flatten(ampel) ohne die schaltbaren Licht-Teile; die Lampen-
## Positionen kommen aus part_transform der licht_*-Teile (relativ zum Root).
## Einbau-Regel der Fahrzeugampel: Ursprung am Mastfuß, Ausleger entlang +X
## (über die ankommende Fahrbahn), Schauseite -Z. Ältere Modelle formt
## [TrafficLightLegacyBoom] um.
## Rein: lädt die GLBs einmalig und cached Mesh + Offsets.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const PED := "res://assets/models/strasse/fussgaengerampel.glb"
## Fahrzeugampel: Gehäuse ohne alle Licht-Teile und Taster.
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
## Fußgängerampel: Gehäuse ohne die beiden Licht-Teile (Taster bleibt drin).
const PED_SKIP: PackedStringArray = ["licht_steh", "licht_geh", "_fern"]
## Lampen-Teile je Art, in der Reihenfolge rot, gelb, grün bzw. steh, geh.
const VEHICLE_LAMPS: PackedStringArray = ["licht_rot", "licht_gelb", "licht_gruen"]
const PED_LAMPS: PackedStringArray = ["licht_steh", "licht_geh"]

## Zusatz-Yaw für GLB-Gehäuse: deren Anzeigeseite ist lokal -Z (Blender +Y),
## unsere Boxen zeigen +Z — darum eine 180°-Drehung je Renderer (A1.1).
const GLB_YAW := PI

static var _housing: Dictionary = {}
static var _lamp_offsets: Dictionary = {}
static var _loaded := false


## Das flache Gehäuse-Mesh der Art ("vehicle"/"ped"); Materialien je Oberfläche.
static func housing_mesh(kind: String) -> ArrayMesh:
	_load()
	return _housing.get(kind, ArrayMesh.new())


## Die Lampen-Offsets der Art relativ zum GLB-Root, indexgleich mit den Lampen.
static func lamp_offsets(kind: String) -> Array[Vector3]:
	_load()
	return _lamp_offsets.get(kind, [])


## GLBs einmalig laden, Gehäuse flach zeichnen, Lampen-Offsets lesen.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_cache("vehicle", AMPEL, VEHICLE_SKIP, VEHICLE_LAMPS)
	_cache("ped", PED, PED_SKIP, PED_LAMPS)


## Platzierung eines GLB-Gehäuses: Anzeigeseite (lokal -Z) zeigt auf [facing].
static func glb_placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## Viertel-Batch für GLB-Gehäuse (A1.4: eine ungefasste MultiMesh zeichnete
## alle Ampeln immer — 5,6 M Primitive je Frame): ein MultiMesh je
## Viertelrechteck, die Sichtende folgt der Sichtstufen-Tabelle.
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


## Ein Art cachen: flaches Gehäuse und Lampen-Offsets aus part_transform.
static func _cache(
	kind: String, glb: String, skip: PackedStringArray, lamps: PackedStringArray
) -> void:
	var inst: Node3D = load(glb).instantiate()
	_housing[kind] = GlbFlattener.flatten(inst, skip, true)
	var offsets: Array[Vector3] = []
	for suffix: String in lamps:
		offsets.append(GlbFlattener.part_transform(inst, suffix).origin)
	_lamp_offsets[kind] = offsets
	if kind == "vehicle" and TrafficLightLegacyBoom.needed(inst):
		_adapt_legacy(kind)
	inst.free()


## Gehäuse und Lampen des alten Modells auf die Einbau-Regel umformen; die
## Fahrzeuglampen sitzen alle am Kopf am Ende des Auslegers.
static func _adapt_legacy(kind: String) -> void:
	_housing[kind] = TrafficLightLegacyBoom.adapt_mesh(_housing[kind])
	var moved: Array[Vector3] = []
	for v: Vector3 in _lamp_offsets[kind]:
		moved.append(TrafficLightLegacyBoom.move(v, TrafficLightLegacyBoom.Part.HEAD))
	_lamp_offsets[kind] = moved
