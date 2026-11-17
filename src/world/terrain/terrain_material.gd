class_name TerrainMaterial
extends RefCounted
## Das geteilte Nacht-Material der Gelände-Meshes (Kacheln und Horizont).
##
## Vertexfarben aus [TerrainMesher], dazu im Shader ein Mond-Schimmer auf den
## zum Mond gewandten Flächen und leuchtende Höhenlinien: so bleiben Hänge,
## Täler und Kämme auch nachts und im Nebel lesbar. Farben aus [NeonPalette].

const SHADER: Shader = preload("res://assets/shaders/terrain_night.gdshader")
## Die Bodenfarben sind für den Stadtboden unter Laternen gedacht; ohne Laternen
## hebt das Gelände sie an.
const ALBEDO_GAIN: float = 1.3
## Grundhelligkeit der Schattenseite (das Umgebungslicht der Stadt ist aus).
const FILL_ENERGY: float = 0.6
## Himmelslicht von oben, additiv (nicht × Bodenfarbe): flache Böden und
## Schattenhänge bleiben nicht schwarz.
const SKY_SHEEN: float = 0.04
const MOON_SHEEN: float = 0.12
const SNOW_SHEEN: float = 0.1
## Linien alle 50 m über Meer, jede fünfte (250 m) kräftiger.
const CONTOUR_SPACING: float = 50.0
const MAJOR_EVERY: float = 5.0
const CONTOUR_ENERGY: float = 0.3
const CONTOUR_MAJOR_ENERGY: float = 0.6

static var _material: ShaderMaterial = null


## Das geteilte Material; wird beim ersten Aufruf angelegt.
static func shared() -> ShaderMaterial:
	if _material == null:
		_material = create()
	return _material


## Ein neues Material mit allen Werten aus Palette, Mond und Höhenfeld.
static func create() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("albedo_gain", ALBEDO_GAIN)
	mat.set_shader_parameter("fill_color", NeonPalette.AMBIENT_SKY)
	mat.set_shader_parameter("fill_energy", FILL_ENERGY)
	mat.set_shader_parameter("sky_sheen", SKY_SHEEN)
	mat.set_shader_parameter("moon_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_direction", NightEnvironment.MOON_DIRECTION.normalized())
	mat.set_shader_parameter("moon_sheen", MOON_SHEEN)
	mat.set_shader_parameter("contour_color", NeonPalette.CONTOUR)
	mat.set_shader_parameter("contour_major_color", NeonPalette.CONTOUR_MAJOR)
	mat.set_shader_parameter("contour_energy", CONTOUR_ENERGY)
	mat.set_shader_parameter("contour_major_energy", CONTOUR_MAJOR_ENERGY)
	mat.set_shader_parameter("contour_spacing", CONTOUR_SPACING)
	mat.set_shader_parameter("major_every", MAJOR_EVERY)
	mat.set_shader_parameter("datum", HeightField.DATUM)
	mat.set_shader_parameter("snow_from", TerrainMesher.SNOW_SEA)
	mat.set_shader_parameter("snow_range", TerrainMesher.SNOW_RANGE)
	mat.set_shader_parameter("snow_sheen", SNOW_SHEEN)
	return mat
