class_name ParkPlanner
extends Object
## Bauplan des Parks: Wiese mit Teich, Weg, Baemen, Baen und Laternen.
##
## Rein und testbar; die Geometrie baut [ParkProps]. Der Weg laft Achsenparallel
## quer ueber das Fach, Baeume stehen auf dem Raster und laufen nie auf Teich
## oder Weg. alle Bauteile bleiben im Fachrect.

const PARK_PITCH := 12.0
const TRUNK_SPAN := Vector2(0.5, 0.5)
const TRUNK_HEIGHT := Vector2(2.6, 3.4)
const TREE_MARGIN := 1.0
## Randabstand des Teichs in seinem Blockfach: 7,4 m, damit der 3-m-Bodenfleck
## einer Laterne (4,35 m vor der Fachkante) nie auf Teichwasser oder Ufer liegt
## (Fehlerliste 11.C, E4).
const POND_MARGIN := 7.4
const POND_SPAN := Vector2(10.0, 18.0)
const POND_JITTER := 2.0
const PATH_WIDTH := 2.2
const PATH_MARGIN := 3.0
const BENCH_STEP := 14.0
const BENCH_OFFSET := 3.4
const BENCH_SIZE := Vector3(1.6, 0.55, 0.7)
const LAMP_STEP := 12.0
const LAMP_OFFSET := 1.4
const VACANT_CHANCE := 0.25
const HALF := 0.5
## Nutzungsarten der Park-Requisite.
enum Kind { TREE, POND, PATH, BENCH, LAMP }


## Daten eines Park-Bauteils: Punkt, Rechteck, Achse oder Mae.
class Spec:
	extends RefCounted
	## Art des Bauteils (ein Wert aus [enum Kind]).
	var kind: int = Kind.TREE
	## Mittelpunkt in der xz-Ebene.
	var center: Vector2 = Vector2.ZERO
	## Rechteck fur Teich und Weg.
	var rect: Rect2 = Rect2(0.0, 0.0, 0.0, 0.0)
	## Achsenrichtung des Weges (ein Wert aus [enum RoadNetwork.Axis]).
	var axis: int = RoadNetwork.Axis.EW
	## Mae des Bauelements (nur Baum).
	var size: Vector3 = Vector3(0.5, 3.0, 0.5)
	## true: Baen oder Laterne auf der nordseite der Achse.
	var north_side: bool = true


## Vollstaendiger Plan eines Blockfachrects: Teich, Weg, Baeume, Baen, Laternen.
static func plan(rect: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var pond := _pond(rect, rng)
	var path := _path(rect, rng)
	var specs: Array[Spec] = []
	specs.append(_spec(Kind.POND, pond))
	specs.append(path)
	specs.append_array(_trees(rect, pond, path.rect, rng))
	specs.append_array(_side_parts(path, pond, rng))
	return specs


## Teich im Fach: mittig eingepasst, mit kleinem Verschieben.
static func _pond(rect: Rect2, rng: RandomNumberGenerator) -> Rect2:
	var inset := rect.grow(-POND_MARGIN)
	var size := Vector2(
		minf(_span(rng, POND_SPAN), inset.size.x), minf(_span(rng, POND_SPAN), inset.size.y)
	)
	var jitter := Vector2(
		rng.randf_range(-POND_JITTER, POND_JITTER), rng.randf_range(-POND_JITTER, POND_JITTER)
	)
	var corner := inset.get_center() + jitter - size * HALF
	var low := inset.position
	var high := inset.end - size
	return Rect2(corner.clamp(low, high), size)


## Querweg durch das Fach: Achse per Zufall, volle Lange mit Randabstand.
static func _path(rect: Rect2, rng: RandomNumberGenerator) -> Spec:
	var horizontal := rng.randf() < 0.5
	var z := rect.get_center().y + rng.randf_range(-4.0, 4.0)
	var x := rect.get_center().x + rng.randf_range(-4.0, 4.0)
	if horizontal:
		return _spec(
			int(Kind.PATH),
			Rect2(
				Vector2(rect.position.x + PATH_MARGIN, z - PATH_WIDTH * HALF),
				Vector2(rect.size.x - PATH_MARGIN * 2.0, PATH_WIDTH)
			),
			int(RoadNetwork.Axis.EW)
		)
	return _spec(
		int(Kind.PATH),
		Rect2(
			Vector2(x - PATH_WIDTH * HALF, rect.position.y + PATH_MARGIN),
			Vector2(PATH_WIDTH, rect.size.y - PATH_MARGIN * 2.0)
		),
		int(RoadNetwork.Axis.NS)
	)


## Baeume auf dem Raster; Teich und Weg sind BaVerbote.
static func _trees(
	rect: Rect2, pond: Rect2, path: Rect2, rng: RandomNumberGenerator
) -> Array[Spec]:
	var specs: Array[Spec] = []
	var z := rect.position.y + PARK_PITCH * HALF
	while z <= rect.end.y - PARK_PITCH * HALF:
		var x := rect.position.x + PARK_PITCH * HALF
		while x <= rect.end.x - PARK_PITCH * HALF:
			var spot := Vector2(x, z)
			if _free(spot, pond, path) and rng.randf() >= VACANT_CHANCE:
				specs.append(_tree(spot, rng))
			x += PARK_PITCH
		z += PARK_PITCH
	return specs


## Baen und Laternen beidseits des Weges, im festen Abstand; Teich ist Bauverbot.
static func _side_parts(path: Spec, pond: Rect2, rng: RandomNumberGenerator) -> Array[Spec]:
	var specs: Array[Spec] = []
	var horizontal := path.axis == int(RoadNetwork.Axis.EW)
	for north: bool in [true, false]:
		var start := path.rect.position.x if horizontal else path.rect.position.y
		var finish := path.rect.end.x if horizontal else path.rect.end.y
		var along := start + BENCH_STEP * HALF
		while along < finish - BENCH_STEP * HALF:
			var spec := _side_item(path.rect, along, north, horizontal, rng)
			if not pond.grow(TREE_MARGIN).has_point(spec.center):
				specs.append(spec)
			along += BENCH_STEP
	return specs


## Ein Baen oder eine Laterne am Wegrand; die Seite entscheidet der Zufall.
static func _side_item(
	path: Rect2, along: float, north: bool, horizontal: bool, rng: RandomNumberGenerator
) -> Spec:
	var spec := Spec.new()
	var side := 1.0 if north else -1.0
	var across := path.get_center().y if horizontal else path.get_center().x
	var off := PATH_WIDTH * HALF + LAMP_OFFSET
	if horizontal:
		spec.center = Vector2(along, across + side * off)
	else:
		spec.center = Vector2(across + side * off, along)
	spec.north_side = north
	spec.kind = int(Kind.BENCH) if rng.randf() < 0.55 else int(Kind.LAMP)
	return spec


## Baum auf einem Baupunkt: Stamm in Laufhoehe.
static func _tree(spot: Vector2, rng: RandomNumberGenerator) -> Spec:
	var spec := Spec.new()
	spec.kind = int(Kind.TREE)
	spec.center = spot
	spec.size = Vector3(TRUNK_SPAN.x, _span(rng, TRUNK_HEIGHT), TRUNK_SPAN.x)
	return spec


## true: der Punkt liegt frei von Teich und Weg (mit Randabstand).
static func _free(spot: Vector2, pond: Rect2, path: Rect2) -> bool:
	return (
		not pond.grow(-TREE_MARGIN).has_point(spot) and not path.grow(TREE_MARGIN).has_point(spot)
	)


## Teich und Weg als Spec mit Achse.
static func _spec(kind: int, rect: Rect2, axis := int(RoadNetwork.Axis.EW)) -> Spec:
	var spec := Spec.new()
	spec.kind = kind
	spec.rect = rect
	spec.center = rect.get_center()
	spec.axis = axis
	return spec


## Zahl aus einem Band, Band.x bis Band.y.
static func _span(rng: RandomNumberGenerator, band: Vector2) -> float:
	return rng.randf_range(band.x, band.y)
