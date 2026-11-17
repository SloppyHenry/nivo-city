class_name TrafficLightAssets
extends RefCounted
## GLB-Gehäuse und Lampen-Offsets der Ampeln (A1.1): das Gehäuse ist
## GlbFlattener.flatten(ampel) ohne die schaltbaren Licht-Teile; die Lampen-
## Positionen kommen aus part_transform der licht_*-Teile (relativ zum Root).
## Rein: lädt die GLBs einmalig und cached Mesh + Offsets.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const PED := "res://assets/models/strasse/fussgaengerampel.glb"
## Fahrzeugampel: Gehäuse ohne alle Licht-Teile und Taster.
const VEHICLE_SKIP: PackedStringArray = [
	"licht_rot", "licht_gelb", "licht_gruen", "licht2_rot", "licht2_gelb", "licht2_gruen", "taster"
]
## Fußgängerampel: Gehäuse ohne die beiden Licht-Teile (Taster bleibt drin).
const PED_SKIP: PackedStringArray = ["licht_steh", "licht_geh"]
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


## Ein MultiMesh für GLB-Gehäuse: das Mesh behält seine Oberflächenmaterialien,
## darum kein material_override.
static func housing_instances(
	node_name: String, mesh: Mesh, transforms: Array[Transform3D]
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	return inst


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
	inst.free()
