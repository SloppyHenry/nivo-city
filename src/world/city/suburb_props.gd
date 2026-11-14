class_name SuburbProps
extends Object
## Requisiten der Vorstadt: je Chunk ein Factory-Knoten mit Hausern und zwei
## MultiMesh-Knoten fur Groundprops und Garagentoren.
##
## alle Requisite liegen im Grundstcksrect und laufen nie auf eine Strasse.
## Der Glow der Garagentoren ist eine eigene Batch mit Glow-Shader.

const GRASS_HEIGHT := 0.1
const GRASS_ROUGHNESS := 0.9
const FENCE_HEIGHT := 1.0
const FENCE_DEPTH := 0.12
const FENCE_GAP := 0.06
const HEDGE_HEIGHT := 0.8
const HEDGE_DEPTH := 0.6
const GARAGE_SIZE := Vector3(3.4, 2.6, 3.4)
const GARAGE_DOOR := Vector3(2.6, 2.2, 0.3)
const TRUNK_SIZE := Vector3(0.45, 3.2, 0.45)
const CANOPY_SIZE := Vector3(2.4, 1.6, 2.4)
const CANOPY_SINK := 0.3
const GARAGE_CHANCE := 0.55
const HEDGE_CHANCE := 0.35
const TREE_CHANCE := 0.35
const GARAGE_INSET := 0.3
const DOOR_INSET := 0.4


## Baut alle SUBURB-Chunks: Hauser als Factory, Props als zwei MultiMeshes.
static func build(chunks: Array[ZoneChunk], map: ZoneMap, rng: RandomNumberGenerator) -> void:
	for chunk: ZoneChunk in chunks:
		if chunk.zone != ZoneMap.Zone.SUBURB:
			continue
		_fill(chunk, map, rng)


## Ein Chunk wird bebaut: Hauser uber alle Fächer, Props uber alle Hauser.
static func _fill(chunk: ZoneChunk, map: ZoneMap, rng: RandomNumberGenerator) -> void:
	var houses: Array[BuildingSpec] = []
	for index: int in chunk.cell_indices:
		houses.append_array(SuburbPlanner.plan(map.cell_rect(index), rng))
	var factory := BuildingFactory.new()
	factory.name = "SuburbHouses"
	chunk.add_child(factory)
	factory.build(houses)
	var statics := PropInstancer.BoxData.new()
	var doors := PropInstancer.BoxData.new()
	for house: BuildingSpec in houses:
		_add_house(house, rng, statics, doors)
	chunk.add_child(PropInstancer.box_batch("SuburbGround", statics, _ground_material()))
	chunk.add_child(PropInstancer.box_batch("SuburbDoors", doors, _door_material()))


## Legt die Requisite eines Grundstcks in die Sammel-Kisten.
static func _add_house(
	house: BuildingSpec,
	rng: RandomNumberGenerator,
	statics: PropInstancer.BoxData,
	doors: PropInstancer.BoxData
) -> void:
	var lot := house.lot
	_place_grass(lot, statics)
	var garage: bool = rng.randf() < GARAGE_CHANCE
	_place_fence(lot, garage, statics)
	if garage:
		_place_garage(lot, statics, doors)
	if rng.randf() < HEDGE_CHANCE:
		_place_hedge(lot, statics)
	if rng.randf() < TREE_CHANCE:
		_place_tree(lot, rng, statics)


## Rasenflche uber dem ganzen Grundstck.
static func _place_grass(lot: Rect2, statics: PropInstancer.BoxData) -> void:
	statics.append(
		PropInstancer.box_on_rect(lot, GRASS_HEIGHT * 0.5, GRASS_HEIGHT), NeonPalette.GRASS
	)


## Zaun an der Vorderkante; der Teil hinter dem Garagentor bleibt frei.
static func _place_fence(lot: Rect2, garage: bool, statics: PropInstancer.BoxData) -> void:
	var width := lot.size.x
	if garage:
		width -= GARAGE_SIZE.x
	statics.append(
		_slab(
			Vector2(lot.position.x, lot.position.y - FENCE_GAP),
			Vector2(width, FENCE_DEPTH),
			GRASS_HEIGHT,
			FENCE_HEIGHT
		),
		NeonPalette.METAL_DARK
	)


## Garagentor an der Vorderseite, als Glow-Instanz.
static func _place_garage(
	lot: Rect2, statics: PropInstancer.BoxData, doors: PropInstancer.BoxData
) -> void:
	var corner := Vector2(lot.end.x - GARAGE_SIZE.x, lot.position.y + GARAGE_INSET)
	statics.append(
		_slab(corner, Vector2(GARAGE_SIZE.x, GARAGE_SIZE.z), GRASS_HEIGHT, GARAGE_SIZE.y),
		NeonPalette.METAL
	)
	var door_corner := Vector2(corner.x + DOOR_INSET, lot.position.y - FENCE_GAP)
	doors.append(
		_slab(door_corner, Vector2(GARAGE_DOOR.x, GARAGE_DOOR.z), GRASS_HEIGHT, GARAGE_DOOR.y),
		NeonPalette.NEON_YELLOW
	)


## Hecke an der Rückseite des Grundstücks.
static func _place_hedge(lot: Rect2, statics: PropInstancer.BoxData) -> void:
	var corner := Vector2(lot.position.x + lot.size.x * 0.3, lot.end.y - HEDGE_DEPTH)
	statics.append(
		_slab(corner, Vector2(lot.size.x * 0.6, HEDGE_DEPTH), GRASS_HEIGHT, HEDGE_HEIGHT),
		NeonPalette.HEDGE
	)


## Baum im Vorgarten links vorn: Stamm und Blätterdach.
static func _place_tree(
	lot: Rect2, rng: RandomNumberGenerator, statics: PropInstancer.BoxData
) -> void:
	var spot := Vector2(lot.position.x + 0.9, lot.position.y + 1.4)
	statics.append(
		_slab(spot, Vector2(TRUNK_SIZE.x, TRUNK_SIZE.z), GRASS_HEIGHT, TRUNK_SIZE.y),
		NeonPalette.TREE_TRUNK
	)
	var canopy := Vector3(
		spot.x + (TRUNK_SIZE.x - CANOPY_SIZE.x) * PropInstancer.HALF,
		GRASS_HEIGHT + TRUNK_SIZE.y - CANOPY_SINK,
		spot.y + (TRUNK_SIZE.z - CANOPY_SIZE.z) * PropInstancer.HALF
	)
	statics.append(PropInstancer.box_centered(canopy, CANOPY_SIZE), _leaf_color(rng))


## Eine der beiden Lauffarben.
static func _leaf_color(rng: RandomNumberGenerator) -> Color:
	if rng.randf() < 0.5:
		return NeonPalette.TREE_LEAF
	return NeonPalette.TREE_LEAF_ALT


## Kasten auf der xz-Ebene: Ecke und Grundhoehe plus Hoehe.
static func _slab(corner: Vector2, size: Vector2, y: float, height: float) -> AABB:
	return AABB(Vector3(corner.x, y, corner.y), Vector3(size.x, height, size.y))


## Stumpfes Material mit Instanzfarben.
static func _ground_material() -> StandardMaterial3D:
	return PropInstancer.plain_material(Color.WHITE, GRASS_ROUGHNESS)


## Leuchtendes Material fur die Garagentoren ohne Blinken.
static func _door_material() -> ShaderMaterial:
	return PropInstancer.glow_material(1.4)
