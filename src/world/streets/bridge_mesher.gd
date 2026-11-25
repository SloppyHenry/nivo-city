class_name BridgeMesher
extends RefCounted
## Brücken (E3 S2.9, B7): Wo eine Kante deutlich über dem Boden liegt, bekommt sie
## eine Randblende (vom Deck-Unterrand bis zur Bordkante), ein Geländer (Pfosten,
## Handlauf mit Neonleiste, Zwischenholm) und Pfeilerpaare mit Querträger im festen
## Abstand. Reine Geometrie; Bodenhöhe aus [GroundHeight].

## Ab dieser Höhe über dem Boden (m) ist eine Kante Brücke.
const MIN_CLEAR := 1.5
## Dicke des Decks unter der Fahrbahn, Höhe der Bordkante und des Geländers in m.
const DECK := 1.2
const CURB := 0.3
const RAIL := 1.15
const RAIL_MID := 0.6
## Halber Querschnitt von Handlauf/Holm und Pfosten in m.
const BAR := 0.07
const POST := 0.09
## Schrittweite entlang der Kante, Pfostenabstand und Pfeilerabstand in m.
const STEP := 2.0
const POST_STEP := 3.0
const PILLAR_STEP := 26.0
## Halbe Säulenkante, Querträger-Höhe und Überstand des Querträgers in m.
const PILLAR_HALF := 0.55
const CAP_H := 0.9
const CAP_OVER := 0.4
## Breite der Neonleiste auf dem Handlauf in m.
const GLOW_W := 0.15


## Brückenflächen: {"deck": Surface (Blende, Geländer, Pfeiler), "glow": Surface}.
static func build(graph: StreetGraph, ground: GroundHeight) -> Dictionary:
	var deck := StreetMesher.Surface.new()
	var glow := StreetMesher.Surface.new()
	for e: StreetGraph.Edge in graph.edges:
		_edge(deck, glow, e, ground)
	return {"deck": deck, "glow": glow}


static func _edge(
	deck: StreetMesher.Surface,
	glow: StreetMesher.Surface,
	e: StreetGraph.Edge,
	ground: GroundHeight
) -> void:
	_run(deck, glow, e.points, StreetGraph.band_half(e.cls), ground, false)


## Randblende, Geländer und Pfeiler für eine als Brücke markierte Linie [points]
## (auch flach), z. B. aus `plan.bridges`.
static func add_marked(
	deck: StreetMesher.Surface,
	glow: StreetMesher.Surface,
	points: Array[Vector3],
	half: float,
	ground: GroundHeight
) -> void:
	_run(deck, glow, points, half, ground, true)


static func _run(
	deck: StreetMesher.Surface,
	glow: StreetMesher.Surface,
	points: Array[Vector3],
	half: float,
	ground: GroundHeight,
	forced: bool
) -> void:
	var length := StreetMesher.path_length(points)
	var prev: Array = []
	var s := 0.0
	var next_pillar := PILLAR_STEP * 0.5
	var next_post := 0.0
	while s <= length:
		var at := StreetMesher.point_at(points, s)
		var p: Vector3 = at[0]
		var floor_y := ground.height_at(p.x, p.z)
		var high := forced or p.y - floor_y > MIN_CLEAR
		if high and not prev.is_empty():
			_walls(deck, glow, prev, at, half)
		if high and s >= next_post:
			_posts(deck, at, half)
			next_post = s + POST_STEP
		if high and s >= next_pillar:
			_pillar(deck, at, floor_y, half)
			next_pillar = s + PILLAR_STEP
		prev = at if high else []
		s += STEP


## Randblende, Handlauf, Zwischenholm und Neonleiste zwischen zwei Querschnitten.
static func _walls(
	deck: StreetMesher.Surface, glow: StreetMesher.Surface, a: Array, b: Array, half: float
) -> void:
	for side: float in [-1.0, 1.0]:
		var pa := edge_point(a, half * side)
		var pb := edge_point(b, half * side)
		var lift := Vector3.UP * StreetMesher.Y_OFFSET
		var bottom := Vector3.DOWN * DECK
		var curb := lift + Vector3.UP * CURB
		deck.add_quad(pa + bottom, pb + bottom, pb + curb, pa + curb)
		var inset := side * -(BAR + 0.03)
		var qa := edge_point(a, half * side + inset) + lift
		var qb := edge_point(b, half * side + inset) + lift
		_bar(deck, qa + Vector3.UP * RAIL, qb + Vector3.UP * RAIL, _lat(a), BAR)
		_bar(deck, qa + Vector3.UP * RAIL_MID, qb + Vector3.UP * RAIL_MID, _lat(a), BAR * 0.7)
		var inward := edge_point(a, (half - GLOW_W) * side) - pa
		var top := lift + Vector3.UP * (RAIL + BAR + 0.005)
		var ga := edge_point(a, half * side + inset - side * BAR) + top
		var gb := edge_point(b, half * side + inset - side * BAR) + top
		var step := inward.normalized() * BAR * 2.0
		glow.add_quad(ga, gb, gb + step, ga + step)


## Geländerpfosten an beiden Rändern bei [at].
static func _posts(deck: StreetMesher.Surface, at: Array, half: float) -> void:
	var lat := _lat(at)
	var dir := Vector3(at[1].x, 0.0, at[1].y)
	for side: float in [-1.0, 1.0]:
		var base := edge_point(at, (half - BAR - 0.03) * side) + Vector3.UP * StreetMesher.Y_OFFSET
		var h := (RAIL - CURB) * 0.5
		_box(deck, base + Vector3.UP * (CURB + h), lat * POST, Vector3.UP * h, dir * POST)


## Pfeilerpaar mit Querträger vom Boden [floor_y] bis unter das Deck bei [at].
static func _pillar(deck: StreetMesher.Surface, at: Array, floor_y: float, half: float) -> void:
	var p: Vector3 = at[0]
	var lat := _lat(at)
	var dir := Vector3(at[1].x, 0.0, at[1].y)
	var top := p.y - DECK - CAP_H
	var h := (top - floor_y) * 0.5
	if h <= 0.0:
		return
	for side: float in [-1.0, 1.0]:
		var c := Vector3(p.x, floor_y + h, p.z) + lat * (half * 0.55 * side)
		_box(deck, c, lat * PILLAR_HALF, Vector3.UP * h, dir * PILLAR_HALF)
	var cap := Vector3(p.x, p.y - DECK - CAP_H * 0.5, p.z)
	_box(deck, cap, lat * (half + CAP_OVER), Vector3.UP * (CAP_H * 0.5), dir * (PILLAR_HALF * 1.6))


static func _lat(at: Array) -> Vector3:
	var d: Vector2 = at[1]
	return Vector3(-d.y, 0.0, d.x)


## Punkt seitlich um [lat] m vom Querschnitt [at] ([Position, Richtung]).
static func edge_point(at: Array, lat: float) -> Vector3:
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	return Vector3(p.x - d.y * lat, p.y, p.z + d.x * lat)


## Quadratischer Stab von [a] nach [b] (Halbkante [r]); [lat] ist die Querrichtung.
static func _bar(
	deck: StreetMesher.Surface, a: Vector3, b: Vector3, lat: Vector3, r: float
) -> void:
	var along := (b - a) * 0.5
	_box(deck, (a + b) * 0.5, lat * r, Vector3.UP * r, along)


## Quader um [c] mit den Halbachsen [ax], [ay], [az] (alle sechs Seiten).
static func _box(
	deck: StreetMesher.Surface, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3
) -> void:
	var axes: Array[Vector3] = [ax, ay, az]
	for k: int in 3:
		var n: Vector3 = axes[k]
		var u: Vector3 = axes[(k + 1) % 3]
		var v: Vector3 = axes[(k + 2) % 3]
		for face: float in [-1.0, 1.0]:
			var m := c + n * face
			deck.add_quad(m - u - v, m + u - v, m + u + v, m - u + v)
