class_name HomeSurfaceLook
extends RefCounted
## Pixel textures of the wallpapers and floors in [HomeFurnishing]: which tile a preset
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
}

## Off: plain colours everywhere (comparison images).
static var enabled := true


static func has(preset_id: String) -> bool:
	return enabled and LOOKS.has(preset_id)


## Painted texture of [param preset_id] (editor card, room).
static func texture(preset_id: String) -> Texture2D:
	return load(DIR % [LOOKS[preset_id][0], "albedo"]) as Texture2D


static func tint(preset_id: String) -> Color:
	return Color.WHITE.darkened(1.0 - float(LOOKS[preset_id][4]))


## Floor material of [param preset_id], [param rough] from the preset.
static func floor_material(preset_id: String, rough: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FLOOR_SHADER
	sm.set_shader_parameter("rough", rough)
	put(sm, preset_id)
	return sm


## Sets the texture of [param preset_id] on [param sm] (a shader with `home_surface.gdshaderinc`).
static func put(sm: ShaderMaterial, preset_id: String) -> void:
	var look: Array = LOOKS[preset_id]
	sm.set_shader_parameter("surf_albedo", texture(preset_id))
	sm.set_shader_parameter("surf_normal", load(DIR % [look[0], "normal"]) as Texture2D)
	sm.set_shader_parameter("surf_tile", float(look[1]))
	sm.set_shader_parameter("surf_contrast", float(look[2]))
	sm.set_shader_parameter("surf_relief", float(look[3]))
	sm.set_shader_parameter("surf_tint", tint(preset_id))
