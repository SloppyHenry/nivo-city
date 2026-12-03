class_name FarMatch
extends RefCounted
## Gleicht die Fern-Stufe eines Gebäudes an die Nah-Stufe an: Modelle, deren Fern-Mesh den
## Umriss nicht trifft und deren Nah-Mesh klein ist, zeigen fern das Nah-Mesh; die übrigen
## bekommen Helligkeitsfaktoren je Modell aus [constant TABLE]
## (erzeugt von `tools/dev/messung/lod_vergleich.gd -- schreib`).

const TABLE := "res://assets/models/fern_abgleich.json"
## Neu aus den Nahmodellen erzeugte Fern-Stufen (`tools/fern/fern_bauen.gd`).
const GENERATED := "res://assets/models_fern/"
## Nah-Mesh als Fern-Stufe nur mit höchstens so vielen Flächen (Draw Calls bleiben).
const NEAR_SURFACES := 1
## Höchste Leuchtstärke der Fern-Stufe (wie im Fern-Shader).
const MAX_ENERGY := 0.9

static var _table: Dictionary = {}
static var _loaded := false


## Eintrag zu [key] ("gruppe/modell"): {"nah": true} oder {"hell": [r, g, b]}.
static func entry(key: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var text := FileAccess.get_file_as_string(TABLE)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		_table = parsed if parsed is Dictionary else {}
	return _table.get(key, {})


## Pfad der erzeugten Fern-Stufe zu [key].
static func generated(key: String) -> String:
	return GENERATED + key.replace("/", "_") + ".res"


## Fern-Mesh zu [key]: erzeugte Stufe, sonst Nah-Mesh oder [param far] mit Faktoren.
static func apply(key: String, near: ArrayMesh, far: Mesh) -> Mesh:
	if ResourceLoader.exists(generated(key)):
		return load(generated(key)) as Mesh
	var e := entry(key)
	if e.get("nah", false) and near.get_surface_count() <= NEAR_SURFACES:
		return near
	if not far is ArrayMesh:
		return far
	var f: Array = e.get("hell", [1.0, 1.0, 1.0])
	var gain := Vector3(float(f[0]), float(f[1]), float(f[2]))
	return scaled(far as ArrayMesh, gain)


## Kopie von [param far], deren Farben und Leuchten je Kanal mit [param gain] gelten.
static func scaled(far: ArrayMesh, gain: Vector3) -> ArrayMesh:
	var out := far.duplicate() as ArrayMesh
	for i: int in out.get_surface_count():
		var mat := out.surface_get_material(i)
		if mat is ShaderMaterial:
			var shader_mat := mat.duplicate() as ShaderMaterial
			shader_mat.set_shader_parameter("gain", gain)
			out.surface_set_material(i, shader_mat)
		elif mat is StandardMaterial3D:
			var std := mat.duplicate() as StandardMaterial3D
			std.albedo_color = _times(std.albedo_color, gain)
			if std.emission_enabled:
				var mean := minf((gain.x + gain.y + gain.z) / 3.0, 1.0)
				std.emission_energy_multiplier = (
					minf(std.emission_energy_multiplier, MAX_ENERGY) * mean
				)
			out.surface_set_material(i, std)
	return out


## Faktor im linearen Farbraum auf eine sRGB-Farbe.
static func _times(c: Color, gain: Vector3) -> Color:
	var lin := c.srgb_to_linear()
	return Color(lin.r * gain.x, lin.g * gain.y, lin.b * gain.z, c.a).linear_to_srgb()
