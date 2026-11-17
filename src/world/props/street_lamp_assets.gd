class_name StreetLampAssets
extends RefCounted
## GLB-Masten und Lichtpunkte der Straßenlaternen (A1.2): der Mast ist
## GlbFlattener.flatten(laterne) ohne die lampe-Teile (die Leuchtköpfe
## bleiben die bestehenden Glow-Boxen); die Lichtpunkte kommen aus den
## extras `lichthoehe_m` / `ausleger_m` (Mittelstreifen: beide Seiten).
## Rein: lädt die GLBs einmalig und cached Mesh + Offsets.

## GLB je Laternenart, indexgleich mit LampLayout.Kind.
const GLB_PATHS: Array[String] = [
	"res://assets/models/strasse/strassenlaterne.glb",
	"res://assets/models/strasse/doppellaterne.glb",
	"res://assets/models/strasse/laterne_alt.glb",
]
## Zusatz-Yaw für GLB-Masten: der Ausleger zeigt lokal auf -Z (Blender +Y),
## unsere Lampen zeigen den Arm auf die Fahrbahn — darum 180° je Renderer.
const GLB_YAW := PI
## Namensbestandteil der schaltbaren Licht-Teile im GLB.
const LAMP_PART: String = "lampe"
## Namensbestandteil der Leuchtmittel-Teile (Bulb-Positionen).
const BULB_PART: String = "licht_lampe"

static var _housing: Array[ArrayMesh] = []
static var _light_offsets: Array[Array] = []
static var _loaded := false


## Das flache Mast-Mesh der Art [kind] (LampLayout.Kind); Oberflächen-
## materialien bleiben am Mesh, darum kein material_override.
static func housing_mesh(kind: int) -> ArrayMesh:
	_load()
	return _housing[kind]


## Die Lichtpunkt-Offsets der Art relativ zum GLB-Root: y = lichthoehe_m,
## z = -ausleger_m (bzw. beide Seiten beim Mittelstreifen).
static func light_offsets(kind: int) -> Array[Vector3]:
	_load()
	return _light_offsets[kind]


## Platzierung eines GLB-Mastes: der Ausleger (lokal -Z) zeigt auf [facing]
## — also zur Fahrbahn.
static func glb_placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## GLBs einmalig laden, Masten flach zeichnen, Lichtpunkte aus den extras.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for k: int in GLB_PATHS.size():
		_cache(k, GLB_PATHS[k])


## Eine Art cachen: Mast ohne lampe-Teile, Lichtpunkte aus den extras.
static func _cache(_kind: int, glb: String) -> void:
	var inst: Node3D = load(glb).instantiate()
	var skip := PackedStringArray()
	for part: Node in inst.find_children("*", "", true, false):
		if LAMP_PART in part.name:
			skip.append(part.name)
	_housing.append(GlbFlattener.flatten(inst, skip, true))
	var extra := GlbMeta.extras(inst)
	var height: float = float(extra.get("lichthoehe_m", 0.0))
	var offsets: Array[Vector3] = []
	if bool(extra.get("mittelstreifen", false)):
		# Mittelstreifen-Laterne ohne ausleger_m: die Arm-Positionen kommen
		# aus den Leuchtmittel-Teilen, die Höhe aus lichthoehe_m.
		for part: Node in inst.find_children("*", "", true, false):
			if BULB_PART in part.name:
				var t := GlbFlattener.part_transform(inst, part.name).origin
				offsets.append(Vector3(t.x, height, t.z))
		offsets.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	else:
		var arm: float = float(extra.get("ausleger_m", 0.0))
		offsets.append(Vector3(0.0, height, -arm))
	_light_offsets.append(offsets)
	inst.free()
