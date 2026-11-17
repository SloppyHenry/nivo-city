class_name WaterProps
extends Object
## Requisiten des Kanals: das immer sichtbare Flussband am Sudrand mit
## Wasserflaeche, Ufermauern, Bruecken ueber die Nord-Sud-Straßen und
## Uferlaternen ([method build_river]).

const WATER_ENERGY := 2.2
## Glow-Shader des Wassers mit den wandernden Glanzlinien.
const WATER_SHADER: Shader = preload("res://assets/shaders/water_glow.gdshader")
const LAMP_ENERGY := 2.4
const BANK_WIDTH := 1.2
const DECK_SIZE := Vector3(0.35, 0.3, 1.0)
const RAIL_SIZE := Vector3(0.3, 0.7, 1.0)
const BRIDGE_MARGIN := 3.0
const LAMP_STEP := 30.0
const LAMP_EDGE := 1.0
const LAMP_POLE := Vector3(0.14, 4.6, 0.14)
const LAMP_HEAD := Vector3(0.45, 0.2, 0.45)
const HALF := 0.5


## Sammel-Kisten des Flussbands.
class Sink:
	extends RefCounted
	var water := PropInstancer.BoxData.new()
	var bodies := PropInstancer.BoxData.new()
	var lights := PropInstancer.BoxData.new()


## Das immer sichtbare Flussband am Sudrand: Wasser, Ufermauern, Bruecken
## und Uferlaternen. Die Bruecken sitzen auf den Nord-Sud-Straßenlinien.
static func build_river(parent: Node3D, config: CityConfig, road_xs: Array[float]) -> void:
	var river := Node3D.new()
	river.name = "River"
	var sink := Sink.new()
	_band(config, sink)
	for x: float in road_xs:
		_bridge(x, config, sink)
	_lamps(config, sink)
	parent.add_child(river)
	river.add_child(
		PropInstancer.box_batch("RiverWater", sink.water, _water_material(WATER_ENERGY))
	)
	river.add_child(PropInstancer.box_batch("RiverBanks", sink.bodies, _stone_material()))
	river.add_child(PropInstancer.box_batch("RiverLamps", sink.lights, _lamp_material()))


## Wasserflaeche und die Ufermauern an Nord- und Sudkante des Bands.
static func _band(config: CityConfig, sink: Sink) -> void:
	var rect := WaterPlanner.river_rect(config.half_extent)
	sink.water.append(
		PropInstancer.box_on_rect(
			rect, WaterPlanner.WATER_BOTTOM, WaterPlanner.WATER_TOP - WaterPlanner.WATER_BOTTOM
		),
		NeonPalette.WATER
	)
	var wall := Vector3(
		rect.size.x, WaterPlanner.WATER_TOP - WaterPlanner.WATER_BOTTOM + 0.7, BANK_WIDTH
	)
	var wall_y := WaterPlanner.WATER_BOTTOM + wall.y * HALF
	sink.bodies.append(
		PropInstancer.box_centered(Vector3(0.0, wall_y, rect.end.y), wall), NeonPalette.STONE
	)
	sink.bodies.append(
		PropInstancer.box_centered(Vector3(0.0, wall_y, rect.position.y), wall), NeonPalette.STONE
	)


## Bruecke ueber das Band: Fahrbahnplatte und zwei Gelaender.
static func _bridge(x: float, config: CityConfig, sink: Sink) -> void:
	var rect := WaterPlanner.river_rect(config.half_extent)
	var width := config.road_half_width * 2.0 + 2.0
	var length := rect.size.y + BRIDGE_MARGIN * 2.0
	var center := Vector3(x, 0.24, rect.get_center().y)
	sink.bodies.append(
		PropInstancer.box_centered(center, Vector3(width, DECK_SIZE.y, length)), NeonPalette.STONE
	)
	for side: int in [1, -1]:
		var rail := Vector3(
			x + float(side) * (width * HALF + 0.3), 0.32 + RAIL_SIZE.y * HALF, center.y
		)
		sink.bodies.append(
			PropInstancer.box_centered(rail, Vector3(RAIL_SIZE.x, RAIL_SIZE.y, length)),
			NeonPalette.METAL_DARK
		)


## Uferlaternen auf der Landseite der Nordmauer, im festen Abstand.
static func _lamps(config: CityConfig, sink: Sink) -> void:
	var shore := WaterPlanner.river_shore(config.half_extent)
	var z := shore + LAMP_EDGE
	var x := -config.half_extent + LAMP_STEP * 0.5
	while x < config.half_extent - LAMP_STEP * 0.5:
		var pole := Vector3(x, LAMP_POLE.y * HALF, z)
		sink.bodies.append(PropInstancer.box_centered(pole, LAMP_POLE), NeonPalette.CURB)
		var head := Vector3(x, LAMP_POLE.y - 0.1, z)
		sink.lights.append(PropInstancer.box_centered(head, LAMP_HEAD), NeonPalette.LAMP_WARM)
		x += LAMP_STEP


## Glow-Material des Wassers: Grundfarbe x Energie mit wandernden Glanzlinien.
static func _water_material(energy: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"spark_color", NeonPalette.WATER_SPARK)
	mat.set_shader_parameter(&"spark_strength", 1.2)
	return mat


## Glow-Material der Uferlichter: leuchtet ohne Blinken.
static func _lamp_material() -> ShaderMaterial:
	return PropInstancer.glow_material(LAMP_ENERGY)


## Stumpfes Material der Stege, Bruecken und Mauern mit Instanzfarben.
static func _stone_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.85)
