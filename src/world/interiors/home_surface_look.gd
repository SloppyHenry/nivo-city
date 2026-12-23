class_name HomeSurfaceLook
extends RefCounted
## Pixel textures of the wallpapers, floors and ceilings in [HomeFurnishing]: which tile a preset
## shows and how strongly. Presets without an entry stay plain colours.

const DIR := "res://assets/textures/home_surfaces/%s_%s.png"
const FLOOR_SHADER := preload("res://src/world/interiors/home_floor.gdshader")

## Preset -> [texture, tile edge in m, contrast, relief, shade]; the shade keeps light
## tiles from glaring under the lamps of the night city.
const LOOKS: Dictionary = {
	"wand_beton": ["wand_warmweiss", 1.6, 0.45, 0.25, 0.62],
	"wand_nachtblau": ["wand_mitternacht", 1.6, 0.25, 0.2, 1.0],
	"wand_ziegel": ["backstein_warm", 1.0, 0.42, 0.5, 0.7],
	"wand_holz": ["akustik_eiche", 1.6, 0.6, 0.5, 0.72],
	"boden_dielen": ["parkett_eiche", 1.6, 0.6, 0.4, 0.72],
	"boden_parkett": ["parkett_fischgraet", 1.6, 0.6, 0.4, 0.7],
	"boden_beton": ["beton_hell", 1.6, 0.6, 0.4, 0.6],
	"boden_fliese": ["fliese_schachbrett", 1.6, 0.6, 0.4, 0.66],
	"boden_teppich": ["teppich_creme", 1.6, 0.5, 0.5, 0.62],
	# Lamps hang close below: a strong relief would turn half of it black.
	"decke_weiss": ["wand_warmweiss", 1.6, 0.5, 0.1, 0.75],
	"decke_beton": ["beton_hell", 1.6, 0.6, 0.1, 0.6],
	"decke_holz": ["decke_holz", 1.6, 0.8, 0.12, 0.7],
	"decke_kassette": ["kassettenwand_creme", 1.6, 0.8, 0.12, 0.72],
	"decke_nacht": ["tapete_sterne_nacht", 1.6, 1.0, 0.05, 1.0],
}

## The ceiling as the home was built.
const PLAIN_CEILING := "decke_putz"

## Rugs whose model is one plain sheet -> its material that gets the carpet weave.
const RUGS: Dictionary = {"teppich_billig": "vx_44566a"}
const RUG_LOOK: Array = ["teppich_creme", 0.8, 0.9, 0.6]
## How much lighter than its plain colour the weave is; its lines darken it again.
const RUG_LIFT := 1.5

## Off: plain colours everywhere (comparison images).
static var enabled := true


static func has(preset_id: String) -> bool:
	return enabled and LOOKS.has(preset_id)


## Painted texture of [param preset_id] (editor card, room).
static func texture(preset_id: String) -> Texture2D:
	return texture_of(LOOKS[preset_id][0], "albedo")


## Tile edge of [param preset_id] (m).
static func tile(preset_id: String) -> float:
	return float(LOOKS[preset_id][1])


static func tint(preset_id: String) -> Color:
	return Color.WHITE.darkened(1.0 - float(LOOKS[preset_id][4]))


## Floor material of [param preset_id], [param rough] from the preset.
static func floor_material(preset_id: String, rough: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FLOOR_SHADER
	sm.set_shader_parameter("rough", rough)
	put(sm, preset_id)
	return sm


## Weaves the plain sheet of rug [param teil] in its own (or chosen) colour.
static func weave(node: Node3D, teil: String) -> void:
	if not enabled or not RUGS.has(teil):
		return
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count():
			var base := mi.get_active_material(s) as StandardMaterial3D
			var own := mi.mesh.surface_get_material(s)
			if base == null or own == null or own.resource_name != RUGS[teil]:
				continue
			var sm := ShaderMaterial.new()
			sm.shader = FLOOR_SHADER
			sm.set_shader_parameter("rough", base.roughness)
			_put(sm, RUG_LOOK, _over_weave(base.albedo_color))
			mi.set_surface_override_material(s, sm)


## Tint that gives the cream weave the colour [param wanted].
static func _over_weave(wanted: Color) -> Color:
	var lin := wanted.srgb_to_linear() * RUG_LIFT
	var pic := texture_of(RUG_LOOK[0], "albedo").get_image()
	if pic.is_compressed():
		pic.decompress()
	pic.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	var mean := pic.get_pixel(0, 0).srgb_to_linear()
	return Color(lin.r / mean.r, lin.g / mean.g, lin.b / mean.b).linear_to_srgb()


## Sets the texture of [param preset_id] on [param sm] (a shader with `home_surface.gdshaderinc`).
static func put(sm: ShaderMaterial, preset_id: String) -> void:
	_put(sm, LOOKS[preset_id], tint(preset_id))


static func _put(sm: ShaderMaterial, look: Array, color: Color) -> void:
	sm.set_shader_parameter("surf_albedo", texture_of(look[0], "albedo"))
	sm.set_shader_parameter("surf_normal", texture_of(look[0], "normal"))
	sm.set_shader_parameter("surf_tile", float(look[1]))
	sm.set_shader_parameter("surf_contrast", float(look[2]))
	sm.set_shader_parameter("surf_relief", float(look[3]))
	sm.set_shader_parameter("surf_tint", color)


static func texture_of(look: String, part: String) -> Texture2D:
	return load(DIR % [look, part]) as Texture2D
