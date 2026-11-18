class_name BroadwayScreens
extends RefCounted
## Bildschirme und Laufschriften der Broadway-Inseln (B22, Blender-Paket
## `neonpixel-broadway-inseln/godot/`): ersetzt die Platzhalter-Materialien
## (Name beginnt mit `bildschirm` bzw. `laufschrift`) durch die Shader.
## Ohne Bildblatt dient die Platzhaltertextur des GLB als Einzelbild.
## Wichtig: Wirkt per Surface-Override, also nicht bei MultiMesh-Instanzen.

const SCREEN_SHADER := preload("bildschirm.gdshader")
const TICKER_SHADER := preload("laufschrift.gdshader")
const SCREEN_PREFIX := "bildschirm"
const TICKER_PREFIX := "laufschrift"


## Tauscht alle Platzhalter unter [root]; liefert die Zahl der Flächen.
## [sheets]: Motiv -> Texture2D oder {"texture", "columns", "rows", "frames", "fps"};
## [tickers]: Farbe ("gelb", "rot", "cyan") -> Texture2D.
static func apply(root: Node, sheets: Dictionary = {}, tickers: Dictionary = {}) -> int:
	var cache := {}
	var count := 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src == null or not is_animated(src.resource_name):
				continue
			if not cache.has(src.resource_name):
				cache[src.resource_name] = _make(src, sheets, tickers)
			mi.set_surface_override_material(s, cache[src.resource_name])
			count += 1
	return count


## true für Materialnamen, die der Shader übernimmt.
static func is_animated(mat_name: String) -> bool:
	return mat_name.begins_with(SCREEN_PREFIX) or mat_name.begins_with(TICKER_PREFIX)


static func _make(src: Material, sheets: Dictionary, tickers: Dictionary) -> ShaderMaterial:
	var mat_name := src.resource_name
	var key := mat_name.get_slice("_", 1)
	var m := ShaderMaterial.new()
	m.resource_name = mat_name
	if mat_name.begins_with(SCREEN_PREFIX):
		m.shader = SCREEN_SHADER
		var e: Variant = sheets.get(key, null)
		var sheet: Dictionary = {"texture": e} if e is Texture2D else {}
		if e is Dictionary:
			sheet = e
		if not sheet.has("texture"):
			sheet["texture"] = _placeholder(src)
		m.set_shader_parameter("frames", sheet["texture"])
		m.set_shader_parameter("columns", sheet.get("columns", 1))
		m.set_shader_parameter("rows", sheet.get("rows", 1))
		m.set_shader_parameter("frame_count", sheet.get("frames", 1))
		m.set_shader_parameter("fps", sheet.get("fps", 4.0))
	else:
		m.shader = TICKER_SHADER
		var t: Variant = tickers.get(key, null)
		m.set_shader_parameter("text", t if t != null else _placeholder(src))
		m.set_shader_parameter("repeats", 1.0 if t == null else 4.0)
	return m


static func _placeholder(src: Material) -> Texture2D:
	var base := src as BaseMaterial3D
	if base == null:
		return null
	return base.emission_texture if base.emission_texture != null else base.albedo_texture
