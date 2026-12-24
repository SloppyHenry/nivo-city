class_name PoolMaterial
extends WaterMaterial
## Water of the basins that belong to houses ([PoolView]): clear and turquoise over tiles, with
## the same waves as all water. Always the simple level: small surfaces, no city to mirror.

const INDOOR: Shader = preload("res://src/world/terrain/water/indoor/pool_indoor.gdshader")
const OPEN: Shader = preload("res://src/world/terrain/water/indoor/pool_open.gdshader")
const BODY_GLOW := 0.55
const SKY_GLOW := 0.03

var roofed := true


func _init(p_roofed := true) -> void:
	roofed = p_roofed
	super(Kind.BASIN)
	set_shader_parameter(&"deep_color", NeonPalette.WATER_SPARK.darkened(0.45))
	set_shader_parameter(&"shallow_color", NeonPalette.WATER_SPARK)
	set_shader_parameter(&"body_glow", BODY_GLOW)
	set_shader_parameter(&"sky_glow", SKY_GLOW)


func refresh() -> void:
	shader = INDOOR if roofed else OPEN
	render_priority = PRIORITY - 1
