class_name IndustryProps
extends Object
## Requisiten der Industrie: je Chunk eine Batch für Bauteile, eine für
## Warnlichter und eine für den Dampf der Kühltürme.
##
## Warnlicht und Dampf nutzen den Glow-Shader; das Warnlicht blinkt mit je
## Instanzphase, der Dampf leuchtet ohne Blinken.

const GRASS_Y := 0.0
const FENCE_HEIGHT := 1.2
const FENCE_DEPTH := 0.15
const FENCE_GAP := 0.8
const BEACON_SIZE := 0.35
const BEACON_ENERGY := 3.2
const BEACON_CYCLE := 1.6
const BEACON_ON := 0.25
const PUFF_SIZE := Vector3(2.2, 1.4, 2.2)
const PUFF_ENERGY := 1.2
const PUFF_COUNT := 3
const PUFF_STEP := 1.35
const NEON_THICKNESS := 0.14
const NEON_ENERGY := 3.6
const NEON_INSET := 0.6
const HALF := 0.5


## Baut alle INDUSTRY-Chunks: Bauteile, Warnlichter und Dampf als Batches.
static func build(chunks: Array[ZoneChunk], map: ZoneMap, rng: RandomNumberGenerator) -> void:
	for chunk: ZoneChunk in chunks:
		if chunk.zone != ZoneMap.Zone.INDUSTRY:
			continue
		_fill(chunk, map, rng)


## Ein Chunk wird bebaut: Bauteile über alle Fächer, Props über alle Bauteile.
static func _fill(chunk: ZoneChunk, map: ZoneMap, rng: RandomNumberGenerator) -> void:
	var specs: Array[IndustryPlanner.Spec] = []
	for index: int in chunk.cell_indices:
		specs.append_array(IndustryPlanner.plan(map.cell_rect(index), rng))
	var bodies := PropInstancer.BoxData.new()
	var beacons := PropInstancer.BoxData.new()
	var puffs := PropInstancer.BoxData.new()
	var neon := PropInstancer.BoxData.new()
	var beacon_customs: Array[Color] = []
	for spec: IndustryPlanner.Spec in specs:
		_add_part(spec, rng, bodies, beacons, beacon_customs, puffs, neon)
	chunk.add_child(PropInstancer.box_batch("IndustryBodies", bodies, _body_material()))
	chunk.add_child(_beacon_batch(beacons, beacon_customs))
	chunk.add_child(PropInstancer.box_batch("IndustrySteam", puffs, _steam_material()))
	chunk.add_child(PropInstancer.box_batch("IndustryNeon", neon, _neon_material()))


## Legt das Bauteil samt Zaun, Dachkante und Warnlicht in die Sammel-Kisten.
static func _add_part(
	spec: IndustryPlanner.Spec,
	rng: RandomNumberGenerator,
	bodies: PropInstancer.BoxData,
	beacons: PropInstancer.BoxData,
	beacon_customs: Array[Color],
	puffs: PropInstancer.BoxData,
	neon: PropInstancer.BoxData
) -> void:
	bodies.append(_body_box(spec), spec.color)
	if spec.kind == IndustryPlanner.Kind.HALL:
		bodies.append(_fence_box(spec), NeonPalette.METAL_DARK)
		neon.append(_neon_slab(spec), _neon_color(rng))
	if spec.kind == IndustryPlanner.Kind.STACK:
		beacons.append(_beacon_box(spec), NeonPalette.SIGNAL_RED)
		beacon_customs.append(_phase_color(spec.beacon_phase))
	if spec.kind == IndustryPlanner.Kind.COOLING:
		_add_puffs(spec, puffs)


## Der gedrehte Kasten eines Bauteils: Grundfläche in Weltkoordinaten.
static func _body_box(spec: IndustryPlanner.Spec) -> AABB:
	var foot := Vector2(spec.size.x, spec.size.z) * HALF
	var corners := _corners(foot, spec.yaw)
	return _edge_box(corners, GRASS_Y, spec.size.y)


## Zaun vor der Halle, entlang der Vorderkante der Halle.
static func _fence_box(spec: IndustryPlanner.Spec) -> AABB:
	var foot := Vector2(spec.size.x, spec.size.z) * HALF
	var corners := _corners(foot, spec.yaw)
	var a := corners[0]
	var b := corners[1]
	var dir := (b - a).normalized()
	var outward := Vector2(dir.y, -dir.x)
	var mid := (a + b) * HALF + outward * FENCE_GAP
	var half_len := a.distance_to(b) * HALF
	var p0 := mid - dir * half_len
	var p1 := mid + dir * half_len + outward * FENCE_DEPTH
	return AABB(
		Vector3(minf(p0.x, p1.x), GRASS_Y, minf(p0.y, p1.y)),
		Vector3(absf(p1.x - p0.x), FENCE_HEIGHT, absf(p1.y - p0.y))
	)


## Warnlicht-Würfel auf der Schlotspitze.
static func _beacon_box(spec: IndustryPlanner.Spec) -> AABB:
	var top := GRASS_Y + spec.size.y
	var half := BEACON_SIZE * HALF
	return AABB(
		Vector3(spec.center.x - half, top - half, spec.center.y - half),
		Vector3(BEACON_SIZE, BEACON_SIZE, BEACON_SIZE)
	)


## Drei Dampf-Cubes über dem Kühlturm, hoch versetzt.
static func _add_puffs(spec: IndustryPlanner.Spec, puffs: PropInstancer.BoxData) -> void:
	var top := GRASS_Y + spec.size.y
	for i: int in PUFF_COUNT:
		var center := Vector3(
			spec.center.x, top + PUFF_SIZE.y * HALF + i * PUFF_STEP, spec.center.y
		)
		puffs.append(PropInstancer.box_centered(center, PUFF_SIZE), NeonPalette.LAMP_COOL)


## Nur r (Phasenversatz) ist als Datenvektor gemeint, keine Farbe.
static func _phase_color(phase: float) -> Color:
	var c := Color.BLACK
	c.r = phase
	return c


## Eckpunkte eines Grundriss-Rechtecks, um den Mittelpunkt gedreht.
static func _corners(foot: Vector2, yaw: float) -> Array[Vector2]:
	var basis := Basis.from_euler(Vector3(0.0, yaw, 0.0))
	var out: Array[Vector2] = []
	var local: Array[Vector2] = [
		Vector2(-foot.x, -foot.y),
		Vector2(foot.x, -foot.y),
		Vector2(foot.x, foot.y),
		Vector2(-foot.x, foot.y)
	]
	for corner: Vector2 in local:
		var world := basis * Vector3(corner.x, 0.0, corner.y)
		out.append(Vector2(world.x, world.z))
	return out


## Achsenparalleler Kasten um die Eckpunkte eines gedrehten Rechtecks.
static func _edge_box(corners: Array[Vector2], y: float, height: float) -> AABB:
	var low := corners[0]
	var high := corners[0]
	for corner: Vector2 in corners:
		low = Vector2(minf(low.x, corner.x), minf(low.y, corner.y))
		high = Vector2(maxf(high.x, corner.x), maxf(high.y, corner.y))
	return AABB(Vector3(low.x, y, low.y), Vector3(high.x - low.x, height, high.y - low.y))


## leuchtende Dachkante der Halle: eine Platte auf der Oberkante.
static func _neon_slab(spec: IndustryPlanner.Spec) -> AABB:
	var foot := Vector2(spec.size.x, spec.size.z) * HALF - Vector2(NEON_INSET, NEON_INSET)
	var corners := _corners(foot, spec.yaw)
	return _edge_box(corners, GRASS_Y + spec.size.y, NEON_THICKNESS)


## Eine Neonfarbe aus der Palette, nach dem Zufall gewählt.
static func _neon_color(rng: RandomNumberGenerator) -> Color:
	var index := rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	return NeonPalette.NEON_COLORS[index]


## Batch der Warnlichter mit Glow-Shader und Instanzphasen.
static func _beacon_batch(
	data: PropInstancer.BoxData, customs: Array[Color]
) -> MultiMeshInstance3D:
	return PropInstancer.boxes(
		"IndustryBeacons", data.boxes, data.colors, _beacon_material(), customs
	)


## Glow-Material des Warnlichts: blinkt je Instanzphase.
static func _beacon_material() -> ShaderMaterial:
	return PropInstancer.glow_material(BEACON_ENERGY, BEACON_CYCLE, BEACON_ON)


## Glow-Material des Dampfes: leuchtet ohne Blinken.
static func _steam_material() -> ShaderMaterial:
	return PropInstancer.glow_material(PUFF_ENERGY)


## Glow-Material der Dachkante: leuchtet ohne Blinken.
static func _neon_material() -> ShaderMaterial:
	return PropInstancer.glow_material(NEON_ENERGY)


## Stumpfes Material mit Instanzfarben aus der Palette.
static func _body_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, 0.9)
