class_name WaterProps
extends Object
## Requisiten des Wassers: je Teich-Chunk eine Sand-Batch, eine Wasser-Batch,
## eine Steg- und Boots-Batch und eine Licht-Batch.
##
## Das Flussband am Sudrand baut [build_river] als immer sichtbarer Knoten:
## Wasserflche, Ufermauern, Brden uber die Nord-Sud-StraBen und die
## Uferlaternen. Teiche stehen auf den Gehwegplatten, darum ragt ihr Wasser
## uber die Bodenhohe hinaus.

const WATER_ENERGY := 2.2
## Glow-Shader des Wassers mit den wandernden Glanzlinien.
const WATER_SHADER: Shader = preload("res://assets/shaders/water_glow.gdshader")
const POND_ENERGY := 2.6
const LAMP_ENERGY := 2.4
const SAND_HEIGHT := 0.1
const WATER_THICKNESS := 0.45
const BANK_WIDTH := 1.2
const DECK_SIZE := Vector3(0.35, 0.3, 1.0)
const RAIL_SIZE := Vector3(0.3, 0.7, 1.0)
const BRIDGE_MARGIN := 3.0
const LAMP_STEP := 30.0
const LAMP_EDGE := 1.0
const LAMP_POLE := Vector3(0.14, 4.6, 0.14)
const LAMP_HEAD := Vector3(0.45, 0.2, 0.45)
const BOAT_HEIGHT := 0.35
const BOAT_LIGHT := Vector3(0.25, 0.22, 0.25)
const HALF := 0.5


## Sammel-Kisten eines Teich-Chunks oder des Flussbands.
class Sink:
	extends RefCounted
	var sand := PropInstancer.BoxData.new()
	var water := PropInstancer.BoxData.new()
	var bodies := PropInstancer.BoxData.new()
	var lights := PropInstancer.BoxData.new()


## Baut alle WATER-Chunks: Ufer, Teich, Steg und Boot.
static func build(chunks: Array[ZoneChunk], map: ZoneMap, rng: RandomNumberGenerator) -> void:
	for chunk: ZoneChunk in chunks:
		if chunk.zone != ZoneMap.Zone.WATER:
			continue
		_fill(chunk, map, rng)


## Ein Teich-Chunk wird bebaut: Sandgrund und die Planung aller Facher.
static func _fill(chunk: ZoneChunk, map: ZoneMap, rng: RandomNumberGenerator) -> void:
	var sink := Sink.new()
	sink.sand.append(PropInstancer.box_on_rect(chunk.rect, 0.0, SAND_HEIGHT), NeonPalette.SAND)
	for index: int in chunk.cell_indices:
		for spec: WaterPlanner.Spec in WaterPlanner.plan(map.cell_rect(index), rng):
			_add_spec(spec, sink)
	chunk.add_child(PropInstancer.box_batch("WaterSand", sink.sand, _sand_material()))
	chunk.add_child(PropInstancer.box_batch("WaterPond", sink.water, _pond_material()))
	chunk.add_child(PropInstancer.box_batch("WaterPiers", sink.bodies, _stone_material()))
	chunk.add_child(PropInstancer.box_batch("WaterLights", sink.lights, _lamp_material()))


## Legt das Bauteil in die Sammel-Kisten des Chunks.
static func _add_spec(spec: WaterPlanner.Spec, sink: Sink) -> void:
	match spec.kind:
		WaterPlanner.Kind.SHORE:
			sink.sand.append(_slab(spec.rect, WaterPlanner.SHORE_TOP), spec.color)
		WaterPlanner.Kind.POND:
			sink.water.append(_slab(spec.rect, WaterPlanner.POND_TOP), spec.color)
		WaterPlanner.Kind.PIER:
			sink.bodies.append(_slab(spec.rect, WaterPlanner.PIER_TOP), spec.color)
		WaterPlanner.Kind.BOAT:
			_boat(spec, sink)


## Boot: Rumpf schwach ins Wasser ge Senkt und ein Licht uber dem Rumpf.
static func _boat(spec: WaterPlanner.Spec, sink: Sink) -> void:
	var hull := Vector3(spec.center.x, WaterPlanner.BOAT_TOP - BOAT_HEIGHT * HALF, spec.center.y)
	sink.bodies.append(
		PropInstancer.box_centered(hull, Vector3(spec.rect.size.x, BOAT_HEIGHT, spec.rect.size.y)),
		spec.color
	)
	var light := Vector3(spec.center.x, WaterPlanner.BOAT_TOP + BOAT_LIGHT.y * HALF, spec.center.y)
	sink.lights.append(PropInstancer.box_centered(light, BOAT_LIGHT), NeonPalette.SIGNAL_RED)


## Kasten uber einem Rechteck mit Oberkante [top].
static func _slab(rect: Rect2, top: float) -> AABB:
	return PropInstancer.box_on_rect(rect, top - WATER_THICKNESS, WATER_THICKNESS)


## Das immer sichtbare Flussband am Sudrand: Wasser, Ufermauern, Brden
## und Uferlaternen. Die Brden sitzen auf den Nord-Sud-StraBenlinien.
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


## Wasserflche und die Ufermauern an Nord- und Sudkante des Bands.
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


## Brde ber das Band: Fahrbahnplatte und zwei Gelnder.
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


## Glow-Material des Teichwassers: etwas heller als der Fluss.
static func _pond_material() -> ShaderMaterial:
	return _water_material(POND_ENERGY)


## Glow-Material des Wassers: Grundfarbe x Energie mit wandernden Glanzlinien.
static func _water_material(energy: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"spark_color", NeonPalette.WATER_SPARK)
	mat.set_shader_parameter(&"spark_strength", 1.2)
	return mat


## Glow-Material der Ufer- und Bootslichter: leuchtet ohne Blinken.
static func _lamp_material() -> ShaderMaterial:
	return PropInstancer.glow_material(LAMP_ENERGY)


## Stumpfes Material des Ufersands mit Instanzfarben.
static func _sand_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.95)


## Stumpfes Material der Stege, Brden und Mauern mit Instanzfarben.
static func _stone_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.85)
