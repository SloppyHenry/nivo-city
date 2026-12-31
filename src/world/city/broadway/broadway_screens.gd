class_name BroadwayScreens
extends RefCounted
## Screens and tickers of the Broadway islands: replaces the placeholder materials of the models
## (name starts with `bildschirm` or `laufschrift`) with the shaders. The clips themselves come
## and go with [BroadwayClips]; until then every screen shows the stills.
## Important: works via surface override, so not on MultiMesh instances.

const SCREEN_SHADER := preload("bildschirm.gdshader")
const TICKER_SHADER := preload("laufschrift.gdshader")
const SCREEN_PREFIX := "bildschirm"
const TICKER_PREFIX := "laufschrift"
const DIR := "res://assets/textures/broadway/"
## Order of the channels in the stills, the lettering and the palette (`pack_clips.py`).
const CHANNELS: PackedStringArray = [
	"nudeln",
	"flasche",
	"gesicht",
	"kino",
	"kurse",
	"wellen",
	"planet",
	"rabatt",
	"turnschuh",
	"parfuem",
	"show",
	"konzert",
	"auto",
	"burger",
	"spiel",
	"stadt",
]
## Rows of the upright lettering per spot of a channel where they are not [constant ROWS].
const UPRIGHT: Dictionary = {
	"gesicht": [116.0, 64.0],
	"kino": [140.0, 140.0],
	"kurse": [140.0, 116.0],
	"wellen": [168.0, 116.0],
	"planet": [116.0, 140.0],
	"turnschuh": [88.0, 116.0],
	"auto": [88.0, 116.0],
}
const ROWS := 116.0
const MAX_PANELS := 32
## Meta on a screen material: the longer side of its largest panel (m).
const SIZE := &"size_m"
## Height of the ticker bands (m), pace of the text (m/s).
const TICKER_M := 1.5
const TICKER_PACE := 3.0


## Swaps all placeholders under [root]; returns the new materials, one per surface.
static func apply(root: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src == null or not is_animated(src.resource_name):
				continue
			var made := make(src.resource_name, PanelSizes.of(mi.mesh, s))
			mi.set_surface_override_material(s, made)
			out.append(made)
	return out


## true for material names the shader takes over.
static func is_animated(mat_name: String) -> bool:
	return mat_name.begins_with(SCREEN_PREFIX) or mat_name.begins_with(TICKER_PREFIX)


## The shader material that takes the place of the placeholder [param mat_name].
static func make(mat_name: String, panels: Dictionary) -> ShaderMaterial:
	var key := mat_name.get_slice("_", 1)
	var m := ShaderMaterial.new()
	m.resource_name = mat_name
	if mat_name.begins_with(SCREEN_PREFIX):
		m.shader = SCREEN_SHADER
		m.set_shader_parameter(&"first_spot", maxi(CHANNELS.find(key), 0) * 2)
		m.set_shader_parameter(
			&"upright", PackedFloat32Array(UPRIGHT.get(key, [ROWS, ROWS]) as Array)
		)
		m.set_shader_parameter(&"aspects", _aspects(panels))
		m.set_meta(SIZE, _largest(panels))
		for part: String in ["stills", "lettering", "palette"]:
			m.set_shader_parameter(part, load(DIR + part + ".png"))
		return m
	m.shader = TICKER_SHADER
	var text := load(DIR + "ticker_%s.png" % key) as Texture2D
	var text_m := TICKER_M * text.get_width() / text.get_height()
	var band_m := 0.0
	for size: Vector2 in panels.values():
		band_m = maxf(band_m, size.x)
	m.set_shader_parameter(&"text", text)
	m.set_shader_parameter(&"repeats", band_m / text_m)
	m.set_shader_parameter(&"speed", TICKER_PACE / text_m)
	return m


static func _largest(panels: Dictionary) -> float:
	var out := 0.0
	for size: Vector2 in panels.values():
		out = maxf(out, maxf(size.x, size.y))
	return out


static func _aspects(panels: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(MAX_PANELS)
	out.fill(1.0)
	for id: int in panels:
		if id < MAX_PANELS:
			var size: Vector2 = panels[id]
			out[id] = size.x / size.y
	return out
