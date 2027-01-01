class_name SolidShapes
extends RefCounted
## Outlines of the street models at body height (what blocks a figure or a car): boxes and
## circles cut from the models by Rust ([code]SolidShapeNative[/code]). Written once into
## [constant FILE] by `tools/dev/solid_shapes.gd`, because the dedicated server ships without
## most models. Tree crowns are left out, only the trunk counts; bushes, flowers and grass
## give way. `test_solid_shapes.gd` checks that the file matches the models.

const FILE := "res://resources/world/solid_shapes.json"
const NATIVE := &"SolidShapeNative"
## Model groups that block; from the plant groups only keys containing one of [constant EXTRA].
const GROUPS: Array[String] = [
	"baeume", "strasse", "park", "plaetze", "props", "kleinkram", "garten", "baustelle"
]
const EXTRA: Array[String] = ["hecke_", "pflanzkuebel"]
const TREES := "baeume/"
## Groups whose models never block, whatever their footprint.
const SOFT: Array[String] = ["buesche", "blumen", "gras", "pflanzen", "dachbausatz", "bildschirme"]
## Houses one drives through or whose deck one walks on: cut like a street model, without the
## booms (they move), the middle stage (it has them down) and stairs ([WorksStairs]).
const GATES: Array[String] = [
	"koeln_wahrzeichen/rheinseilbahn",
	"kraftwerk/kw_einlauf",
	"kraftwerk/kw_werkstor",
	"ruine/ruine_einlauf",
	"ruine/ruine_schutzbau",
	"ruine/ruine_werkstor",
	"ruine/ruine_zaun_gerade",
	"weltwahrzeichen/lumenbluete",
]
## Wide squares with something big in the middle: its radius (m). One outline has few pieces, so
## over the whole square a bench would block metres around itself; here the middle and every
## field of [constant FIELD] (m) around it are cut on their own.
const SQUARES: Dictionary[String, float] = {"weltwahrzeichen/lumenbluete": 14.0}
const FIELD := 8.0
const BOOMS: PackedStringArray = ["_schranke_l", "_schranke_r", "_mitte", "_treppe"]
## Bridge pier foot ([BridgePierModel]).
const PIER := "bruecke/fuss"
const PIER_PATH := BridgePierModel.DIR + "fuss.glb"
## Height band (m) of the cut: above kerbs and slabs, below signs and roofs; trunks lower,
## before the branches start.
const BAND := Vector2(0.35, 1.5)
const TRUNK := Vector2(0.3, 0.7)
## Parts that are not the thing itself (far stage, glow, seasonal and inner parts).
const SKIP: PackedStringArray = ["_fern", "_lichter", "_innen", "_moebel", "_schnee"]
const CROWN := "_krone"
## The steam above a manhole cover.
const STEAM := "strasse/kanaldeckel_dampf"

static var _all: Dictionary = {}


## Whether [param key] ("group/model") is one of the models that get an outline.
static func wanted(key: String) -> bool:
	if key == STEAM or PropModels.wall_height(key) > 0.0:  # signs on walls hang above everyone
		return false
	if YardModels.has(key) or GROUPS.has(key.get_slice("/", 0)) or key == PIER or GATES.has(key):
		return true
	return EXTRA.any(func(part: String) -> bool: return key.contains(part))


## Outline of [param key]: height, then x, z, half x, half z per piece (a circle has half z
## 0); empty if it does not block.
static func of(key: String) -> PackedFloat32Array:
	if _all.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if raw is Dictionary:
			for k: String in raw:
				_all[k] = PackedFloat32Array(raw[k] as Array)
	return _all.get(key, PackedFloat32Array())


## Middle of the first piece of [param key] in the model (a lamp's pole stands beside its origin).
static func middle(key: String) -> Vector3:
	var s := of(key)
	return Vector3(s[1], 0.0, s[2]) if s.size() >= 5 else Vector3.INF


## All wanted models under assets/models, plus [constant PIER].
static func keys() -> Array[String]:
	var out: Array[String] = [PIER]
	out.append_array(YardModels.YARDS.keys())
	out.append_array(AirportModels.outlined())
	out.append_array(HarbourModels.QUAYS)
	out.append_array(GATES)
	for group: String in GROUPS + SOFT:
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + group):
			var key := group + "/" + f.get_basename()
			if f.ends_with(".glb") and wanted(key):
				out.append(key)
	out.sort()
	return out


## Cuts [param key] anew from its GLB.
static func cut(key: String) -> PackedFloat32Array:
	var path := PIER_PATH if key == PIER else BuildingAssets.path(key)
	var root := (load(path) as PackedScene).instantiate() as Node3D
	if key.begins_with("strasse/"):
		FurnitureMeshFix.apply(root, key.get_file())
	var tree := key.begins_with(TREES)
	var skip := SKIP.duplicate()
	if tree:
		skip.append(CROWN)
	if GATES.has(key):
		skip.append_array(BOOMS)
	var mesh := GlbFlattener.flatten(root, skip, true)
	root.free()
	var band := TRUNK if tree else BAND
	var faces := mesh.get_faces()
	var out := PackedFloat32Array()
	for part: PackedVector3Array in _fields(faces, SQUARES.get(key, INF)):
		var cut_out: PackedFloat32Array = ClassDB.class_call_static(
			NATIVE, &"outline", part, band.x, band.y
		)
		if out.is_empty() or cut_out.is_empty():
			out.append_array(cut_out)
		else:
			out[0] = maxf(out[0], cut_out[0])
			out.append_array(cut_out.slice(1))
	if YardModels.YARDS.has(key):
		out.append_array(YardModels.furniture_outline(key))
	return out


## The triangles [param faces] within [param core] (m) of the middle, then those of every field.
static func _fields(faces: PackedVector3Array, core: float) -> Array[PackedVector3Array]:
	if core == INF:
		return [faces]
	var parts: Dictionary[Vector2i, PackedVector3Array] = {}
	for i: int in range(0, faces.size(), 3):
		var mid := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var at := Vector2(mid.x, mid.z)
		var field := Vector2i.MAX if at.length() < core else Vector2i((at / FIELD).floor())
		if not parts.has(field):
			parts[field] = PackedVector3Array()
		parts[field].append_array(faces.slice(i, i + 3))
	return parts.values()


## Writes [constant FILE] from all models; returns how many block.
static func write() -> int:
	var lines: PackedStringArray = []
	for key: String in keys():
		var shape := cut(key)
		if shape.is_empty():
			continue
		var values: PackedStringArray = []
		for v: float in shape:
			values.append(String.num(v, 3))
		lines.append('"%s": [%s]' % [key, ", ".join(values)])
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return 0
	f.store_string("{\n" + ",\n".join(lines) + "\n}\n")
	f.close()
	_all.clear()
	return lines.size()
