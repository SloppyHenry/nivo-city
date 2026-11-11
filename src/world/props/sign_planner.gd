class_name SignPlanner
extends RefCounted
## Verteilt Neonschilder auf die Straßenfassaden der nahen Gebäude.
##
## Die Regeln folgen dem Mockup: hochgestellte Schrift an hohen Fassaden,
## Ladenschilder über dem Erdgeschoss und Werbeflächen auf hohen Dächern.
## Deterministisch über den übergebenen Zufallsgenerator: gleicher Seed ergibt
## dieselben Schilder. Es entstehen nur Baupläne ([SignSpec], keine Nodes),
## deshalb ist das Ergebnis frei testbar.

## Texte für hochgestellte Schilder.
const VERTICAL_TEXTS: PackedStringArray = [
	"RAMEN", "HOTEL", "BAR", "SUSHI", "TAXI", "CLUB",
	"NEON", "PIXEL", "DISCO", "KEBAB", "BYTE", "NUDEL",
]
## Texte für Ladenschilder.
const SHOP_TEXTS: PackedStringArray = [
	"24/7", "ARCADE", "KARAOKE", "CAFE", "VOXEL BAR",
	"NOODLES", "KIOSK", "TATTOO", "PIZZA", "LIVE",
]
## Texte für Werbeflächen auf dem Dach.
const BILLBOARD_TEXTS: PackedStringArray = ["PIXEL", "VOXEL", "NEON", "BYTE"]
## Wahrscheinlichkeit für ein hochgestelltes Schild je Fassade.
const VERTICAL_CHANCE: float = 0.65
## Ab dieser Höhe kommt ein hochgestelltes Schild infrage.
const VERTICAL_MIN_HEIGHT: float = 8.0
## Höhe eines einzelnen Buchstabens.
const LETTER_HEIGHT: float = 0.9
## Zwischenraum über und unter den Buchstaben.
const VERTICAL_PAD: float = 0.3
## Dicke der Schrift (Tiefe des Schildkörpers).
const VERTICAL_THICK: float = 0.18
## Ausladung des Schilds quer zur Fassade (Leserichtung).
const VERTICAL_DEPTH: float = 1.15
## Abstand vom Mauerwerk bis zur Schildmitte.
const VERTICAL_OUT: float = 0.7
## Höhenband der Unterkante (x = tiefste, y = höchste Lage).
const VERTICAL_BASE := Vector2(5.0, 12.0)
## Abstand zur Dachkante, den das Schild unterschreitet.
const ROOF_CLEARANCE: float = 0.5
## Bereich der Lage entlang der Fassade (0..1).
const ALONG_RANGE := Vector2(0.15, 0.85)
## Wahrscheinlichkeit für ein Ladenschild je Fassade.
const SHOP_CHANCE: float = 0.5
## Höhe der Ladenschildmitte über Boden.
const SHOP_Y: float = 3.3
## Höhe des Ladenschilds.
const SHOP_HEIGHT: float = 0.85
## Ausladung des Ladenschilds aus der Fassade.
const SHOP_DEPTH: float = 0.12
## Anteil der Fassadenlänge, den das Ladenschild maximal deckt.
const SHOP_WIDTH_FACTOR: float = 0.7
## Breite eines Buchstabens am Ladenschild.
const LETTER_WIDTH: float = 0.55
## Zwischenraum an den Enden des Ladenschilds.
const SHOP_PAD: float = 0.6
## Ab dieser Dachhöhe darf eine Werbefläche stehen.
const BILLBOARD_MIN_HEIGHT: float = 18.0
## Wahrscheinlichkeit für eine Werbefläche je Gebäude.
const BILLBOARD_CHANCE: float = 0.2
## Höhe der Werbefläche.
const BILLBOARD_HEIGHT: float = 2.6
## Dicke der Werbefläche.
const BILLBOARD_DEPTH: float = 0.2
## Breite eines Buchstabens an der Werbefläche.
const BILLBOARD_LETTER: float = 0.9
## Zwischenraum an den Enden der Werbefläche.
const BILLBOARD_PAD: float = 1.0
## Abstand der Werbefläche über der Dachkante.
const BILLBOARD_LIFT: float = 0.4
## Wahrscheinlichkeit für ein flackerndes Schild.
const FLICKER_CHANCE: float = 0.25
## Dauer eines Flackerzyklus' (für den Phasenversatz).
const FLICKER_CYCLE: float = 5.3
## Toleranz bei Vergleich von Fassaden- und Grundstückskanten.
const EDGE_EPSILON: float = 0.01
## Hälfte (für Mitte und Mittelpunkt einer Länge).
const HALF: float = 0.5
## Mögliche Blickrichtungen der Fassaden (Nord, Süd, West, Ost).
const DIRECTIONS: Array[Vector3] = [
	Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0),
]


## Verteilt alle Schilder der nahen Gebäude und liefert die Baupläne.
static func plan(
	buildings: Array[BuildingSpec],
	lots: Array[Rect2],
	rng: RandomNumberGenerator
) -> Array[SignSpec]:
	var result: Array[SignSpec] = []
	for b: BuildingSpec in buildings:
		if not b.near:
			continue
		var lot: Rect2 = _lot_of(b, lots)
		for dir: Vector3 in DIRECTIONS:
			if _is_street_face(b.footprint, lot, dir):
				_plan_face(b, dir, rng, result)
		_maybe_billboard(b, rng, result)
	return result


## Grundstück, in dem das Gebäude liegt; sonst die eigene Grundfläche.
static func _lot_of(b: BuildingSpec, lots: Array[Rect2]) -> Rect2:
	for lot: Rect2 in lots:
		if lot.grow(EDGE_EPSILON).encloses(b.footprint):
			return lot
	return b.footprint


## Ist die Fassadenseite in [dir] die dem Straßenraum zugewandte?
static func _is_street_face(r: Rect2, lot: Rect2, dir: Vector3) -> bool:
	if dir.z < 0.0:
		return absf(r.position.y - lot.position.y) < EDGE_EPSILON
	if dir.z > 0.0:
		return absf(r.end.y - lot.end.y) < EDGE_EPSILON
	if dir.x < 0.0:
		return absf(r.position.x - lot.position.x) < EDGE_EPSILON
	return absf(r.end.x - lot.end.x) < EDGE_EPSILON


## Länge der Fassadenlinie in [dir] (in xz gemessen).
static func _face_length(r: Rect2, dir: Vector3) -> float:
	if absf(dir.z) > HALF:
		return r.size.x
	return r.size.y


## Punkt auf der Fassadenlinie (y = 0) beim Anteil [along] (0..1).
static func _face_point(r: Rect2, dir: Vector3, along: float) -> Vector3:
	if absf(dir.z) > HALF:
		var x: float = lerpf(r.position.x, r.end.x, along)
		var z: float = r.position.y if dir.z < 0.0 else r.end.y
		return Vector3(x, 0.0, z)
	var z2: float = lerpf(r.position.y, r.end.y, along)
	var x2: float = r.position.x if dir.x < 0.0 else r.end.x
	return Vector3(x2, 0.0, z2)


## Setzt Schilder auf eine dem Straßenraum zugewandte Fassade.
static func _plan_face(
	b: BuildingSpec,
	dir: Vector3,
	rng: RandomNumberGenerator,
	result: Array[SignSpec]
) -> void:
	if b.height > VERTICAL_MIN_HEIGHT and rng.randf() < VERTICAL_CHANCE:
		_add_vertical(b, dir, rng, result)
	if rng.randf() < SHOP_CHANCE:
		_add_shop(b, dir, rng, result)


## Hochgestellte Schrift seitlich an der Fassade (in Leserichtung quer).
static func _add_vertical(
	b: BuildingSpec,
	dir: Vector3,
	rng: RandomNumberGenerator,
	result: Array[SignSpec]
) -> void:
	var text: String = VERTICAL_TEXTS[rng.randi_range(0, VERTICAL_TEXTS.size() - 1)]
	var h: float = float(text.length()) * LETTER_HEIGHT + VERTICAL_PAD
	var max_base: float = minf(VERTICAL_BASE.y, b.height - ROOF_CLEARANCE - h)
	if max_base < VERTICAL_BASE.x:
		return
	var base: float = rng.randf_range(VERTICAL_BASE.x, max_base)
	var along: float = rng.randf_range(ALONG_RANGE.x, ALONG_RANGE.y)
	var p: Vector3 = _face_point(b.footprint, dir, along)
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.VERTICAL
	spec.text = text
	spec.center = p + dir * VERTICAL_OUT + Vector3.UP * (base + h * HALF)
	spec.normal = Vector3(-dir.z, 0.0, dir.x)
	spec.size = Vector3(VERTICAL_DEPTH, h, VERTICAL_THICK)
	spec.facade_width = _face_length(b.footprint, dir)
	_finish(spec, rng)
	result.append(spec)


## Ladenschild quer über der Fassade, mittig und in Erdgeschosshöhe.
static func _add_shop(
	b: BuildingSpec,
	dir: Vector3,
	rng: RandomNumberGenerator,
	result: Array[SignSpec]
) -> void:
	var text: String = SHOP_TEXTS[rng.randi_range(0, SHOP_TEXTS.size() - 1)]
	var face: float = _face_length(b.footprint, dir)
	var w: float = minf(
		face * SHOP_WIDTH_FACTOR,
		float(text.length()) * LETTER_WIDTH + SHOP_PAD
	)
	var p: Vector3 = _face_point(b.footprint, dir, HALF)
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.SHOP
	spec.text = text
	spec.center = p + dir * (SHOP_DEPTH * HALF) + Vector3.UP * SHOP_Y
	spec.normal = dir
	spec.size = Vector3(w, SHOP_HEIGHT, SHOP_DEPTH)
	spec.facade_width = face
	_finish(spec, rng)
	result.append(spec)


## Werbefläche mittig über dem Dach, wenn das Gebäude hoch genug ist.
static func _maybe_billboard(
	b: BuildingSpec,
	rng: RandomNumberGenerator,
	result: Array[SignSpec]
) -> void:
	if b.top_height() <= BILLBOARD_MIN_HEIGHT or rng.randf() >= BILLBOARD_CHANCE:
		return
	var text: String = BILLBOARD_TEXTS[rng.randi_range(0, BILLBOARD_TEXTS.size() - 1)]
	var dir: Vector3 = DIRECTIONS[rng.randi_range(0, DIRECTIONS.size() - 1)]
	var top: Rect2 = b.top_rect()
	var w: float = minf(
		float(text.length()) * BILLBOARD_LETTER + BILLBOARD_PAD,
		_face_length(top, dir)
	)
	var c2: Vector2 = top.get_center()
	var spec := SignSpec.new()
	spec.kind = SignSpec.Kind.BILLBOARD
	spec.text = text
	spec.center = Vector3(
		c2.x,
		b.top_height() + BILLBOARD_LIFT + BILLBOARD_HEIGHT * HALF,
		c2.y
	)
	spec.normal = dir
	spec.size = Vector3(w, BILLBOARD_HEIGHT, BILLBOARD_DEPTH)
	spec.facade_width = w
	_finish(spec, rng)
	result.append(spec)


## Farbe, Flackern und Phasenversatz eines Schilds.
static func _finish(spec: SignSpec, rng: RandomNumberGenerator) -> void:
	var index: int = rng.randi_range(0, NeonPalette.NEON_COLORS.size() - 1)
	spec.color = NeonPalette.NEON_COLORS[index]
	spec.flicker = rng.randf() < FLICKER_CHANCE
	spec.flicker_phase = rng.randf() * FLICKER_CYCLE
