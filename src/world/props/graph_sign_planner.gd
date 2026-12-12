class_name GraphSignPlanner
extends RefCounted
## Neon signs for the GLB buildings of the city: per building the
## footprint edge closest to a street gets a shop sign with
## [constant SHOP_CHANCE]; tall groups also get vertical lettering with
## [constant VERTICAL_CHANCE]. Dimensions and texts
## as in the old SignPlanner. Deterministic via [rng].

## Texts for vertical signs (default: German).
const VERTICAL_TEXTS: PackedStringArray = [
	"RAMEN",
	"HOTEL",
	"BAR",
	"SUSHI",
	"TAXI",
	"CLUB",
	"NEON",
	"PIXEL",
	"DISCO",
	"KEBAB",
	"KINO",
	"NUDEL",
]
## English texts for vertical signs (same count as [constant VERTICAL_TEXTS]).
const VERTICAL_TEXTS_EN: PackedStringArray = [
	"RAMEN",
	"HOTEL",
	"BAR",
	"SUSHI",
	"TAXI",
	"CLUB",
	"NEON",
	"PIXEL",
	"DISCO",
	"DINER",
	"CINEMA",
	"NOODLE",
]
## Texts for vertical signs per language (same count per language for deterministic RNG).
const VERTICAL_TEXTS_BY_LANG: Dictionary = {
	"de": VERTICAL_TEXTS,
	"en": VERTICAL_TEXTS_EN,
}
## Texts for shop signs (default: German).
const SHOP_TEXTS: PackedStringArray = [
	"24/7",
	"SPIELHALLE",
	"KARAOKE",
	"CAFE",
	"VOXEL BAR",
	"IMBISS",
	"KIOSK",
	"TATTOO",
	"PIZZA",
	"LIVE",
]
## English texts for shop signs (same count as [constant SHOP_TEXTS]).
const SHOP_TEXTS_EN: PackedStringArray = [
	"24/7",
	"ARCADE",
	"KARAOKE",
	"CAFE",
	"VOXEL BAR",
	"NOODLES",
	"NEWSSTAND",
	"TATTOO",
	"PIZZA",
	"LIVE",
]
## Texts for shop signs per language (same count per language for deterministic RNG).
const SHOP_TEXTS_BY_LANG: Dictionary = {
	"de": SHOP_TEXTS,
	"en": SHOP_TEXTS_EN,
}
## Height of a single letter.
const LETTER_HEIGHT: float = 0.9
## Gap above and below the letters.
const VERTICAL_PAD: float = 0.3
## Thickness of the lettering (depth of the sign body).
const VERTICAL_THICK: float = 0.18
## Projection of the sign across the facade (reading direction).
const VERTICAL_DEPTH: float = 1.15
## Distance from the masonry to the sign center.
const VERTICAL_OUT: float = 0.7
## Height of the shop sign center above ground.
const SHOP_Y: float = 3.3
## Height of the shop sign.
const SHOP_HEIGHT: float = 0.85
## Projection of the shop sign from the facade.
const SHOP_DEPTH: float = 0.12
## Largest share of the facade length the shop sign covers.
const SHOP_WIDTH_FACTOR: float = 0.7
## Width of one letter on the shop sign.
const LETTER_WIDTH: float = 0.55
## Gap at the ends of the shop sign.
const SHOP_PAD: float = 0.6
## Probability of a flickering sign.
const FLICKER_CHANCE: float = 0.25
## Length of one flicker cycle (for the phase offset).
const FLICKER_CYCLE: float = 5.3
## Groups without signs (own screens or fenced in).
const SKIP: Array[String] = ["broadway", "industrie", "werkviertel"]
## Groups with tall facades (vertical lettering possible).
const TALL: Array[String] = ["hochhaeuser", "wolkenkratzer", "stadtbauten", "bahnhofsviertel"]
const SHOP_CHANCE := 0.45
const VERTICAL_CHANCE := 0.4
## Facades farther than this from a street center get no sign (m).
const MAX_STREET_DIST := 22.0
## Grid spacing of the street sample points (m).
const CELL := 8.0
## Height band of the bottom edge of vertical lettering.
const VERTICAL_BASE := Vector2(5.0, 9.0)


## Vertical sign texts for [param language], falling back to the default list.
static func vertical_texts(language: String) -> PackedStringArray:
	return VERTICAL_TEXTS_BY_LANG.get(language, VERTICAL_TEXTS) as PackedStringArray


## Shop sign texts for [param language], falling back to the default list.
static func shop_texts(language: String) -> PackedStringArray:
	return SHOP_TEXTS_BY_LANG.get(language, SHOP_TEXTS) as PackedStringArray


## All signs for [buildings] in [param language] (empty = active setting).
static func plan(
	graph: StreetGraph,
	buildings: Array[GlbPlacement],
	rng: RandomNumberGenerator,
	language: String = ""
) -> Array[SignSpec]:
	var lang: String = language if not language.is_empty() else AssetLanguage.active()
	var grid := _street_grid(graph)
	var out: Array[SignSpec] = []
	for b: GlbPlacement in buildings:
		if SKIP.has(b.group) or b.footprint.size() < 3:
			continue
		var face := _street_face(b.footprint, grid)
		if face.is_empty():
			continue
		var y := b.transform.origin.y
		if rng.randf() < SHOP_CHANCE:
			out.append(_shop(face, y, rng, lang))
		if TALL.has(b.group) and rng.randf() < VERTICAL_CHANCE:
			out.append(_vertical(face, y, rng, lang))
	return out


## Sample points of all edges every [constant CELL] m in grid cells.
static func _street_grid(graph: StreetGraph) -> Dictionary:
	var grid := {}
	for e: StreetGraph.Edge in graph.edges:
		var len := StreetMesher.path_length(e.points)
		var s := 0.0
		while s <= len:
			var p: Vector3 = StreetMesher.point_at(e.points, s)[0]
			var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if not grid.has(c):
				grid[c] = PackedVector2Array()
			var arr: PackedVector2Array = grid[c]
			arr.append(Vector2(p.x, p.z))
			grid[c] = arr
			s += CELL * 0.5
	return grid


## Edge closest to a street: {mid, normal (Vector3, outward), length}; empty = none.
static func _street_face(fp: PackedVector2Array, grid: Dictionary) -> Dictionary:
	var centroid := Vector2.ZERO
	for q: Vector2 in fp:
		centroid += q
	centroid /= float(fp.size())
	var best := {}
	var best_d := MAX_STREET_DIST
	for k: int in fp.size():
		var a := fp[k]
		var b := fp[(k + 1) % fp.size()]
		var mid := (a + b) * 0.5
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		if n.dot(mid - centroid) < 0.0:
			n = -n
		var d := _nearest(grid, mid)
		if d < best_d and a.distance_to(b) > 3.0:
			best_d = d
			best = {"mid": mid, "normal": Vector3(n.x, 0.0, n.y), "length": a.distance_to(b)}
	return best


static func _nearest(grid: Dictionary, p: Vector2) -> float:
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var best := INF
	for dx: int in range(-3, 4):
		for dz: int in range(-3, 4):
			for q: Vector2 in grid.get(c + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, p.distance_to(q))
	return best


static func _shop(
	face: Dictionary, y: float, rng: RandomNumberGenerator, language: String
) -> SignSpec:
	var texts := shop_texts(language)
	var text: String = texts[rng.randi_range(0, texts.size() - 1)]
	var length: float = face["length"]
	var w := minf(length * SHOP_WIDTH_FACTOR, float(text.length()) * LETTER_WIDTH + SHOP_PAD)
	var mid: Vector2 = face["mid"]
	var n: Vector3 = face["normal"]
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.SHOP
	spec.text = text
	spec.center = (Vector3(mid.x, y + SHOP_Y, mid.y) + n * (SHOP_DEPTH * 0.5))
	spec.normal = n
	spec.size = Vector3(w, SHOP_HEIGHT, SHOP_DEPTH)
	spec.facade_width = length
	_finish(spec, rng)
	return spec


static func _vertical(
	face: Dictionary, y: float, rng: RandomNumberGenerator, language: String
) -> SignSpec:
	var texts := vertical_texts(language)
	var text: String = texts[rng.randi_range(0, texts.size() - 1)]
	var h := float(text.length()) * LETTER_HEIGHT + VERTICAL_PAD
	var base := rng.randf_range(VERTICAL_BASE.x, VERTICAL_BASE.y)
	var mid: Vector2 = face["mid"]
	var n: Vector3 = face["normal"]
	var along := Vector3(-n.z, 0.0, n.x)
	var shift := (rng.randf() - 0.5) * 0.6 * float(face["length"])
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.VERTICAL
	spec.text = text
	spec.center = (Vector3(mid.x, y + base + h * 0.5, mid.y) + n * VERTICAL_OUT + along * shift)
	spec.normal = along
	spec.size = Vector3(VERTICAL_DEPTH, h, VERTICAL_THICK)
	spec.facade_width = face["length"]
	_finish(spec, rng)
	return spec


static func _finish(spec: SignSpec, rng: RandomNumberGenerator) -> void:
	var index: int = rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	spec.color = NeonPalette.NEON_COLORS[index]
	spec.flicker = rng.randf() < FLICKER_CHANCE
	spec.flicker_phase = rng.randf() * FLICKER_CYCLE
