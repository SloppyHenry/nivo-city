class_name BridgeMesher
extends RefCounted
## Brücken (E3 S2.9): Wo eine Kante deutlich über dem Boden liegt, bekommt sie
## Brückenkanten (Seitenwand vom Deck-Unterrand bis zur Brüstung), eine
## Neonleiste auf der Brüstung und Pfeiler im festen Abstand. Reine
## Geometrie; Bodenhöhe aus [GroundHeight].

## Ab dieser Höhe über dem Boden (m) ist eine Kante Brücke.
const MIN_CLEAR := 1.5
## Dicke des Decks unter der Fahrbahn und Höhe der Brüstung in m.
const DECK := 1.2
const PARAPET := 1.0
## Schrittweite entlang der Kante und Pfeilerabstand in m.
const STEP := 2.0
const PILLAR_STEP := 30.0
## Halbe Kantenlänge eines Pfeilers und Breite der Neonleiste in m.
const PILLAR_HALF := 0.7
const GLOW_W := 0.15


## Brückenflächen: {"deck": Surface (Wände, Pfeiler), "glow": Surface}.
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
	var half := StreetGraph.band_half(e.cls)
	var length := StreetMesher.path_length(e.points)
	var prev: Array = []
	var s := 0.0
	var next_pillar := PILLAR_STEP * 0.5
	while s <= length:
		var at := StreetMesher.point_at(e.points, s)
		var p: Vector3 = at[0]
		var high := p.y - ground.height_at(p.x, p.z) > MIN_CLEAR
		if high and not prev.is_empty():
			_walls(deck, glow, prev, at, half)
		if high and s >= next_pillar:
			_pillar(deck, p, ground.height_at(p.x, p.z))
			next_pillar = s + PILLAR_STEP
		prev = at if high else []
		s += STEP


## Seitenwände und Neonleiste zwischen zwei Querschnitten [a] und [b].
static func _walls(
	deck: StreetMesher.Surface, glow: StreetMesher.Surface, a: Array, b: Array, half: float
) -> void:
	for side: float in [-1.0, 1.0]:
		var pa := _edge_point(a, half * side)
		var pb := _edge_point(b, half * side)
		var top := Vector3.UP * (StreetMesher.Y_OFFSET + PARAPET)
		var bottom := Vector3.DOWN * DECK
		deck.add_quad(pa + bottom, pb + bottom, pb + top, pa + top)
		var inward := _edge_point(a, (half - GLOW_W) * side) - _edge_point(a, half * side)
		glow.add_quad(pa + top, pb + top, pb + top + inward, pa + top + inward)


static func _edge_point(at: Array, lat: float) -> Vector3:
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	return Vector3(p.x - d.y * lat, p.y, p.z + d.x * lat)


## Quaderpfeiler vom Boden [floor_y] bis unter das Deck bei [p].
static func _pillar(deck: StreetMesher.Surface, p: Vector3, floor_y: float) -> void:
	var y0 := floor_y
	var y1 := p.y - DECK
	var h := PILLAR_HALF
	var c: Array[Vector2] = [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]
	for k: int in 4:
		var u := c[k]
		var v := c[(k + 1) % 4]
		deck.add_quad(
			Vector3(p.x + u.x, y0, p.z + u.y),
			Vector3(p.x + v.x, y0, p.z + v.y),
			Vector3(p.x + v.x, y1, p.z + v.y),
			Vector3(p.x + u.x, y1, p.z + u.y)
		)
