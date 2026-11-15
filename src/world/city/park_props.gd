class_name ParkProps
extends Object
## Requisiten des Parks: je Chunk eine Rasen-Batch, eine Bau-Batch (Baeume,
## Baen, Weg, Laternen), eine Wasser-Batch und eine Licht-Batch.
##
## Park-Lichter leuchten nur als Glow und melden keine Quellen ans
## [LightBudget]; echte Lichter bleiben dem Laternenpool vorbehalten.

const GRASS_HEIGHT := 0.1
const WATER_THICKNESS := 0.45
const TOP := 0.2
const SHORE_TOP := 0.24
const PATH_TOP := 0.2
const CANOPY_SIZE := Vector3(2.4, 1.8, 2.4)
const CANOPY_SINK := 0.3
const BENCH_BASE := 0.1
const LAMP_HEIGHT := 3.6
const LAMP_POLE := Vector3(0.12, 3.6, 0.12)
const LAMP_HEAD := Vector3(0.4, 0.22, 0.4)
const EDGE_WIDTH := 0.16
const EDGE_HEIGHT := 0.08
const POND_MARGIN := 1.2
const WATER_ENERGY := 2.4
const GLOW_ENERGY := 1.0
const LAMP_ENERGY := 1.6
## Glow-Shader des Wassers mit den wandernden Glanzlinien.
const WATER_SHADER: Shader = preload("res://assets/shaders/water_glow.gdshader")
const HALF := 0.5


## Sammel-Kisten eines Park-Chunks.
class Sink:
	extends RefCounted
	var ground := PropInstancer.BoxData.new()
	var bodies := PropInstancer.BoxData.new()
	var water := PropInstancer.BoxData.new()
	var lights := PropInstancer.BoxData.new()


## Baut alle PARK-Chunks: Rasen, Baeume, Teich, Weg, Baen, Laternen.
static func build(chunks: Array[ZoneChunk], map: ZoneMap, rng: RandomNumberGenerator) -> void:
	for chunk: ZoneChunk in chunks:
		if chunk.zone != ZoneMap.Zone.PARK:
			continue
		_fill(chunk, map, rng)


## Ein Park-Chunk wird bebaut: Rasengrund und die Planung aller Facher.
static func _fill(chunk: ZoneChunk, map: ZoneMap, rng: RandomNumberGenerator) -> void:
	var sink := Sink.new()
	var shore := WaterPlanner.river_shore(map.config.half_extent)
	var ground := PropInstancer.rect_north(chunk.rect, shore)
	if ground.size.y > 0.0:
		sink.ground.append(PropInstancer.box_on_rect(ground, 0.0, GRASS_HEIGHT), NeonPalette.GRASS)
	for index: int in chunk.cell_indices:
		var cell := PropInstancer.rect_north(map.cell_rect(index), shore)
		if cell.size.y <= 0.0:
			continue
		for spec: ParkPlanner.Spec in ParkPlanner.plan(cell, rng):
			_add_spec(spec, rng, sink)
	chunk.add_child(PropInstancer.box_batch("ParkGround", sink.ground, _ground_material()))
	chunk.add_child(PropInstancer.box_batch("ParkBodies", sink.bodies, _body_material()))
	chunk.add_child(PropInstancer.box_batch("ParkWater", sink.water, _water_material()))
	chunk.add_child(PropInstancer.box_batch("ParkLights", sink.lights, _glow_material()))


## Legt das Bauteil in die Sammel-Kisten des Chunks.
static func _add_spec(spec: ParkPlanner.Spec, rng: RandomNumberGenerator, sink: Sink) -> void:
	match spec.kind:
		ParkPlanner.Kind.TREE:
			_tree(spec, rng, sink)
		ParkPlanner.Kind.POND:
			_pond(spec.rect, sink)
		ParkPlanner.Kind.PATH:
			_path(spec, sink)
		ParkPlanner.Kind.BENCH:
			_bench(spec, sink)
		ParkPlanner.Kind.LAMP:
			_lamp(spec.center, sink)


## Baum: Stamm und Blaetterdach aus der Lauffarbe.
static func _tree(spec: ParkPlanner.Spec, rng: RandomNumberGenerator, sink: Sink) -> void:
	var trunk := Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y * HALF, spec.center.y)
	sink.bodies.append(PropInstancer.box_centered(trunk, spec.size), NeonPalette.TREE_TRUNK)
	var canopy := Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y - CANOPY_SINK, spec.center.y)
	sink.bodies.append(PropInstancer.box_centered(canopy, CANOPY_SIZE), _leaf_color(rng))


## Teich: Ufersand als Ring und Wasser flach uber den Platten.
static func _pond(rect: Rect2, sink: Sink) -> void:
	sink.bodies.append(_slab(rect.grow(POND_MARGIN), SHORE_TOP), NeonPalette.SAND)
	sink.water.append(_slab(rect, TOP), NeonPalette.POND)


## Weg: Platte mit zwei leuchtenden Randlinien.
static func _path(spec: ParkPlanner.Spec, sink: Sink) -> void:
	var rect := spec.rect
	sink.bodies.append(_slab(rect, PATH_TOP), NeonPalette.CURB)
	var horizontal := spec.axis == int(RoadNetwork.Axis.EW)
	for side: int in [1, -1]:
		var across := (
			rect.get_center().y + float(side) * (rect.size.y * HALF + EDGE_WIDTH * HALF)
			if horizontal
			else rect.get_center().x + float(side) * (rect.size.x * HALF + EDGE_WIDTH * HALF)
		)
		var edge := Vector3(
			rect.get_center().x if horizontal else across,
			PATH_TOP + EDGE_HEIGHT * HALF,
			rect.get_center().y if horizontal else across
		)
		var edge_size := (
			Vector3(rect.size.x, EDGE_HEIGHT, EDGE_WIDTH)
			if horizontal
			else Vector3(EDGE_WIDTH, EDGE_HEIGHT, rect.size.y)
		)
		sink.lights.append(PropInstancer.box_centered(edge, edge_size), NeonPalette.NEON_GREEN)


## Baen Achsenparallel: Lange entlang der Wegachse.
static func _bench(spec: ParkPlanner.Spec, sink: Sink) -> void:
	var size := (
		ParkPlanner.BENCH_SIZE
		if spec.axis == int(RoadNetwork.Axis.EW)
		else Vector3(ParkPlanner.BENCH_SIZE.z, ParkPlanner.BENCH_SIZE.y, ParkPlanner.BENCH_SIZE.x)
	)
	var spot := Vector3(spec.center.x, BENCH_BASE + size.y * HALF, spec.center.y)
	sink.bodies.append(PropInstancer.box_centered(spot, size), NeonPalette.METAL_DARK)


## Laterne am Weg: Mast und schwacher Glow, keine echte Lichtquelle.
static func _lamp(center: Vector2, sink: Sink) -> void:
	var pole := Vector3(center.x, GRASS_HEIGHT + LAMP_POLE.y * HALF, center.y)
	sink.bodies.append(PropInstancer.box_centered(pole, LAMP_POLE), NeonPalette.CURB)
	var head := Vector3(center.x, LAMP_HEIGHT - 0.1, center.y)
	sink.lights.append(PropInstancer.box_centered(head, LAMP_HEAD), NeonPalette.LAMP_COOL)


## Kasten uber einem Rechteck mit Oberkante [top].
static func _slab(rect: Rect2, top: float) -> AABB:
	return PropInstancer.box_on_rect(rect, top - WATER_THICKNESS, WATER_THICKNESS)


## Eine der beiden Lauffarben der Blaetter.
static func _leaf_color(rng: RandomNumberGenerator) -> Color:
	return NeonPalette.TREE_LEAF if rng.randf() < 0.5 else NeonPalette.TREE_LEAF_ALT


## Glow-Material des Teichwassers mit den wandernden Glanzlinien.
static func _water_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mat.set_shader_parameter(&"energy", WATER_ENERGY)
	mat.set_shader_parameter(&"spark_color", NeonPalette.WATER_SPARK)
	mat.set_shader_parameter(&"spark_strength", 1.2)
	return mat


## Glow-Material der Parklichter: leuchtet ohne Blinken.
static func _glow_material() -> ShaderMaterial:
	return PropInstancer.glow_material(GLOW_ENERGY)


## Stumpfes Material des Rasens mit Instanzfarben.
static func _ground_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.9)


## Stumpfes Material der Bauten mit Instanzfarben.
static func _body_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.85)
