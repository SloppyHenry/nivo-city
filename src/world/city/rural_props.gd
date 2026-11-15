class_name RuralProps
extends Object
## Requisiten des Landes: je Chunk eine Batch fur Grund und Felder, eine fur
## Hofbauten, eine blinkende Warnlicht-Batch und eine schwache Glow-Batch.
##
## Die Windrad-Rotoren drehen in einem [Rotor]-Knoten pro Chunk als eine
## MultiMesh-Batch. Hof- und Windrad-Laternen melden ihre Quellpunkte an das
## [LightBudget], damit nur die kameranaechsten wirklich leuchten.

const GRASS_HEIGHT := 0.1
const GRASS_ROUGHNESS := 0.9
const ROOF_MARGIN := 0.6
const ROOF_THICKNESS := 0.35
const HUB_SIZE := Vector3(0.9, 0.9, 0.9)
const BLADE_SIZE := Vector3(0.35, 8.0, 0.35)
const BLADE_COUNT := 3
const BLADE_TURN := TAU / 3.0
const ROTOR_SPEED := 1.15
const BEACON_SIZE := 0.35
const BEACON_ENERGY := 3.2
const BEACON_CYCLE := 1.6
const BEACON_ON := 0.25
const LAMP_HEIGHT := 5.0
const LAMP_HEAD := Vector3(0.45, 0.18, 0.45)
const GLOW_ENERGY := 1.2
const ARM_SIZE := Vector3(3.2, 0.25, 0.6)
const ARM_UPPER := 0.62
const ARM_LOWER := 0.78
const INSULATOR := Vector3(0.3, 0.3, 0.3)
const CANOPY_SIZE := Vector3(2.4, 1.6, 2.4)
const CANOPY_SINK := 0.3
const TRANSFORMER := Vector3(1.6, 1.6, 1.6)
const TRANSFORMER_COUNT := 3
const YARD_EDGE := 0.12
const HALF := 0.5


## Sammel-Kisten eines Chunks: alle Listen fuellen sich beim Bau.
class Sink:
	extends RefCounted
	var ground := PropInstancer.BoxData.new()
	var bodies := PropInstancer.BoxData.new()
	var glow := PropInstancer.BoxData.new()
	var beacons := PropInstancer.BoxData.new()
	var customs: Array[Color] = []
	var hubs: Array[Vector3] = []
	var yaws: Array[float] = []
	var phases: Array[float] = []
	var lamps: Array[Vector3] = []
	var lamp_colors: Array[Color] = []


## Drehende Rotoren eines Chunks: eine MultiMesh-Batch uber allen Windraedern.
class Rotor:
	extends Node3D
	## Blade-Instanzen aller Windraeder dieses Chunks.
	var blades: MultiMeshInstance3D = null
	## Nabenhoehe je Windrad in Weltkoordinaten.
	var hubs: Array[Vector3] = []
	## Achsrichtung je Windrad (Grad um die y-Achse).
	var yaws: Array[float] = []
	## Startdrehung je Windrad (Grad).
	var phases: Array[float] = []
	## Drehgeschwindigkeit der Rotoren (Grad pro Sekunde).
	var speed := RuralProps.ROTOR_SPEED
	## Auflaufende Drehzeit in Sekunden.
	var _turn := 0.0

	## jede Blade-Instanz dreht um ihre eigene Nabenhoehe.
	func _process(delta: float) -> void:
		_turn += delta * speed
		var mesh := blades.multimesh
		var index := 0
		for i: int in hubs.size():
			for b: int in RuralProps.BLADE_COUNT:
				var spin := _turn + phases[i] + float(b) * RuralProps.BLADE_TURN
				mesh.set_instance_transform(index, RuralProps._blade(hubs[i], yaws[i], spin))
				index += 1


## Baut alle RURAL-Chunks: Grund, Bauten, Glow, Blinklicht und Rotoren.
static func build(
	chunks: Array[ZoneChunk], map: ZoneMap, rng: RandomNumberGenerator, budget: LightBudget
) -> void:
	for chunk: ZoneChunk in chunks:
		if chunk.zone != ZoneMap.Zone.RURAL:
			continue
		_fill(chunk, map, rng, budget)


## Ein Chunk wird bebaut: Felder und Bauten uber alle Fächer der Gruppe.
static func _fill(
	chunk: ZoneChunk, map: ZoneMap, rng: RandomNumberGenerator, budget: LightBudget
) -> void:
	var sink := Sink.new()
	var shore := WaterPlanner.river_shore(map.config.half_extent)
	var ground := PropInstancer.rect_north(chunk.rect, shore)
	if ground.size.y > 0.0:
		sink.ground.append(PropInstancer.box_on_rect(ground, 0.0, GRASS_HEIGHT), NeonPalette.GRASS)
	for index: int in chunk.cell_indices:
		var cell := PropInstancer.rect_north(map.cell_rect(index), shore)
		if cell.size.y <= 0.0:
			continue
		for spec: RuralPlanner.Spec in RuralPlanner.plan(cell, rng):
			_add_spec(spec, rng, sink)
	chunk.add_child(PropInstancer.box_batch("RuralGround", sink.ground, _ground_material()))
	chunk.add_child(PropInstancer.box_batch("RuralBodies", sink.bodies, _body_material()))
	chunk.add_child(PropInstancer.box_batch("RuralGlow", sink.glow, _glow_material()))
	chunk.add_child(_beacon_batch(sink.beacons, sink.customs))
	if not sink.hubs.is_empty():
		chunk.add_child(_rotor(sink.hubs, sink.yaws, sink.phases))
	if budget != null and not sink.lamps.is_empty():
		budget.add_sources(sink.lamps, sink.lamp_colors)


## Legt das Bauteil nebst Requisite in die Sammel-Kisten des Chunks.
static func _add_spec(spec: RuralPlanner.Spec, rng: RandomNumberGenerator, sink: Sink) -> void:
	if spec.kind == RuralPlanner.Kind.FIELD:
		sink.ground.append(_slab(spec), spec.color)
		return
	match spec.kind:
		RuralPlanner.Kind.BARN:
			_barn(spec, sink)
		RuralPlanner.Kind.SILO:
			sink.bodies.append(_slab(spec), spec.color)
		RuralPlanner.Kind.WINDMILL:
			_windmill(spec, rng, sink)
		RuralPlanner.Kind.PYLON:
			_pylon(spec, sink)
		RuralPlanner.Kind.YARD:
			_yard(spec, sink)
		RuralPlanner.Kind.TREE:
			_tree(spec, rng, sink)


## Kasten ueber dem Grund: Feldstreifen und Baukoerper sitzen auf der Rasenflche.
static func _slab(spec: RuralPlanner.Spec) -> AABB:
	return PropInstancer.box_centered(
		Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y * HALF, spec.center.y), spec.size
	)


## Dachplatte ueber der Scheune, etwas groesser als der Korper.
static func _roof(spec: RuralPlanner.Spec) -> AABB:
	var top := GRASS_HEIGHT + spec.size.y + ROOF_THICKNESS * HALF
	var size := Vector3(spec.size.x + ROOF_MARGIN, ROOF_THICKNESS, spec.size.z + ROOF_MARGIN)
	return PropInstancer.box_centered(Vector3(spec.center.x, top, spec.center.y), size)


## Hof, Scheune: Korper, Dach und moeglichst ein Hoflicht.
static func _barn(spec: RuralPlanner.Spec, sink: Sink) -> void:
	sink.bodies.append(_slab(spec), spec.color)
	sink.bodies.append(_roof(spec), NeonPalette.ROOF_PROP)
	if spec.lamp:
		_lamp(spec.center, sink)


## Windrad: Turm, Nabe, Blinklicht und die Rotoren des Chunks.
static func _windmill(spec: RuralPlanner.Spec, rng: RandomNumberGenerator, sink: Sink) -> void:
	sink.bodies.append(_slab(spec), spec.color)
	var hub := Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y + HUB_SIZE.y * HALF, spec.center.y)
	sink.bodies.append(PropInstancer.box_centered(hub, HUB_SIZE), NeonPalette.METAL)
	var beacon := hub + Vector3.UP * (HUB_SIZE.y + BEACON_SIZE) * HALF
	sink.beacons.append(
		PropInstancer.box_centered(beacon, Vector3.ONE * BEACON_SIZE), NeonPalette.SIGNAL_RED
	)
	sink.customs.append(_phase_color(spec.beacon_phase))
	sink.hubs.append(hub)
	sink.yaws.append(rng.randf() * PI)
	sink.phases.append(rng.randf() * TAU)
	if spec.lamp:
		_lamp(spec.center, sink)


## Mast: Schaft, zwei Querarme und schwache Isolatoren.
static func _pylon(spec: RuralPlanner.Spec, sink: Sink) -> void:
	sink.bodies.append(_slab(spec), spec.color)
	for ratio: float in [ARM_UPPER, ARM_LOWER]:
		var arm := Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y * ratio, spec.center.y)
		sink.bodies.append(PropInstancer.box_centered(arm, ARM_SIZE), NeonPalette.METAL_DARK)
		for side: int in [1, -1]:
			var spot := arm + Vector3.RIGHT * float(side) * ARM_SIZE.x * HALF
			sink.glow.append(PropInstancer.box_centered(spot, INSULATOR), NeonPalette.NEON_YELLOW)


## Umspannwerk: Plattform, Transformatoren und eine leuchtende Kante.
static func _yard(spec: RuralPlanner.Spec, sink: Sink) -> void:
	sink.bodies.append(_slab(spec), spec.color)
	var step := spec.size.x * 0.35
	var top := GRASS_HEIGHT + spec.size.y
	for i: int in TRANSFORMER_COUNT:
		var x := spec.center.x - spec.size.x * 0.3 + float(i) * step
		var spot := Vector3(x, top + TRANSFORMER.y * HALF, spec.center.y)
		sink.bodies.append(PropInstancer.box_centered(spot, TRANSFORMER), NeonPalette.METAL)
	var edge := Vector3(spec.center.x, top + YARD_EDGE * HALF, spec.center.y)
	var size := Vector3(spec.size.x - 1.0, YARD_EDGE, spec.size.z - 1.0)
	sink.glow.append(PropInstancer.box_centered(edge, size), NeonPalette.NEON_GREEN)
	if spec.lamp:
		_lamp(spec.center, sink)


## Baum: Stamm und Blaetterdach aus der Lauffarbe.
static func _tree(spec: RuralPlanner.Spec, rng: RandomNumberGenerator, sink: Sink) -> void:
	sink.bodies.append(_slab(spec), spec.color)
	var canopy := Vector3(spec.center.x, GRASS_HEIGHT + spec.size.y - CANOPY_SINK, spec.center.y)
	sink.bodies.append(PropInstancer.box_centered(canopy, CANOPY_SIZE), _leaf_color(rng))


## Laterne am Bauteil: Mast im Korper, Kopf als Glow, Quelle fuer das Budget.
static func _lamp(center: Vector2, sink: Sink) -> void:
	var pole := Vector3(center.x, GRASS_HEIGHT + LAMP_HEIGHT * HALF, center.y)
	sink.bodies.append(
		PropInstancer.box_centered(pole, Vector3(0.14, LAMP_HEIGHT, 0.14)), NeonPalette.CURB
	)
	var head := Vector3(center.x, LAMP_HEIGHT - 0.1, center.y)
	sink.glow.append(PropInstancer.box_centered(head, LAMP_HEAD), NeonPalette.LAMP_WARM)
	sink.lamps.append(Vector3(center.x, 0.0, center.y))
	sink.lamp_colors.append(NeonPalette.LAMP_WARM)


## Eine der beiden Lauffarben der Blaetter.
static func _leaf_color(rng: RandomNumberGenerator) -> Color:
	if rng.randf() < 0.5:
		return NeonPalette.TREE_LEAF
	return NeonPalette.TREE_LEAF_ALT


## Nur r (Phasenversatz) ist als Datenvektor gemeint, keine Farbe.
static func _phase_color(phase: float) -> Color:
	var c := Color.BLACK
	c.r = phase
	return c


## Blade-Transform: der Rotor dreht um die Achse des Windrades.
static func _blade(hub: Vector3, yaw: float, spin: float) -> Transform3D:
	var rotor := Basis(Vector3.UP, yaw).rotated(Vector3.FORWARD, spin)
	var offset := rotor * Vector3(0.0, BLADE_SIZE.y * HALF, 0.0)
	return Transform3D(rotor * Basis.from_scale(BLADE_SIZE), hub + offset)


## Rotoren eines Chunks: eine Instanz je Klinge, alle drehen gemeinsam.
static func _rotor(hubs: Array[Vector3], yaws: Array[float], phases: Array[float]) -> Rotor:
	var rotor := Rotor.new()
	rotor.name = "RuralRotors"
	rotor.hubs = hubs
	rotor.yaws = yaws
	rotor.phases = phases
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var blades: Array[Transform3D] = []
	for i: int in hubs.size():
		for b: int in BLADE_COUNT:
			blades.append(_blade(hubs[i], yaws[i], float(b) * BLADE_TURN + phases[i]))
	rotor.blades = PropInstancer.transforms(
		"Blades", mesh, blades, PropInstancer.EMPTY_COLORS, _blade_material()
	)
	rotor.add_child(rotor.blades)
	return rotor


## Batch der Warnlichter mit Glow-Shader und Instanzphasen.
static func _beacon_batch(
	data: PropInstancer.BoxData, customs: Array[Color]
) -> MultiMeshInstance3D:
	return PropInstancer.boxes("RuralBeacons", data.boxes, data.colors, _beacon_material(), customs)


## Glow-Material des Blinklichts: blinkt je Instanzphase.
static func _beacon_material() -> ShaderMaterial:
	return PropInstancer.glow_material(BEACON_ENERGY, BEACON_CYCLE, BEACON_ON)


## Glow-Material der schwachen Land-Lichter: leuchtet ohne Blinken.
static func _glow_material() -> ShaderMaterial:
	return PropInstancer.glow_material(GLOW_ENERGY)


## Stumpfes Material der Felder und Hoefe mit Instanzfarben.
static func _ground_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, GRASS_ROUGHNESS)


## Stumpfes Material der Bauten mit Instanzfarben.
static func _body_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.85)


## Material der Klingen: hell genug, um bei Nacht gesehen zu werden.
static func _blade_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(NeonPalette.STONE, 0.8)
