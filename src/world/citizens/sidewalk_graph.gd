class_name SidewalkGraph
extends RefCounted
## Gehweg-Graph für Fußgänger: rein Geometrie, keine Nodes.
##
## Die Knoten liegen als [Vector2] in der xz-Ebene; gebaut von
## [GraphSidewalks]. Der zu einem Überweg gehörende Index einer Kante wird in
## [code]_crossings[/code] abgelegt (Schlüssel [code]a * KEY_BASE + b[/code]
## mit a < b).

const KEY_BASE: int = 100000

## Knotenpunkte der Fußgängerwege.
var nodes: Array[Vector2] = []
## Nachbarschaft: Eintrag i ist [Array[int]] der Nachbarn von Knoten i.
var neighbors: Array = []
## Höhe des Bordsteins, in der die Figuren stehen.
var sidewalk_y: float = 0.0
## Überweg-Index je Kante, Schlüssel wie oben beschrieben.
var _crossings: Dictionary = {}


## Schlüssel für die Kante a-b mit a < b.
static func _key(a: int, b: int) -> int:
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	return lo * KEY_BASE + hi


## Fügt einen Knoten hinzu und gibt seinen Index zurück.
func _add_node(point: Vector2) -> int:
	nodes.append(point)
	neighbors.append([] as Array[int])
	return nodes.size() - 1


## Knoten von außen anlegen ([GraphSidewalks]).
func add_node(point: Vector2) -> int:
	return _add_node(point)


## Kante a-b als Überweg [k] eintragen (verbindet beide Knoten).
func set_crossing(a: int, b: int, k: int) -> void:
	_link(a, b)
	_crossings[_key(a, b)] = k


## Index des Knotens mit dem geringsten Abstand zu [point]; -1 über [limit].
func _nearest(point: Vector2, limit: float) -> int:
	var best: int = -1
	var best_dist: float = limit * limit
	for i: int in nodes.size():
		var d: float = nodes[i].distance_squared_to(point)
		if d < best_dist:
			best_dist = d
			best = i
	return best


## Index des nächsten Knotens zu [point].
func nearest_node(point: Vector2) -> int:
	return _nearest(point, INF)


## Verbindet zwei Knoten beidseitig, falls die Kante fehlt.
func _link(a: int, b: int) -> void:
	if a == b:
		return
	if not neighbors[a].has(b):
		(neighbors[a] as Array[int]).append(b)
	if not neighbors[b].has(a):
		(neighbors[b] as Array[int]).append(a)


## Verbindet zwei Knoten beidseitig (öffentliche Variante von [method]_link).
func connect_nodes(a: int, b: int) -> void:
	_link(a, b)


## Überweg-Index der Kante a-b oder -1, wenn kein Überweg auf der Kante liegt.
func crossing_between(a: int, b: int) -> int:
	var index: Variant = _crossings.get(_key(a, b), -1)
	if index is int:
		return index as int
	return -1


## Länge der Kante a-b.
func edge_length(a: int, b: int) -> float:
	return nodes[a].distance_to(nodes[b])


## Zufälliger Nachbar von [current]; [previous] wird nur gewählt, wenn es
## keine Alternative gibt. Bei Nachbarn mit Überweg gleiches Gewicht.
func pick_next(current: int, previous: int, rng: RandomNumberGenerator) -> int:
	var options: Array[int] = []
	for n: int in neighbors[current]:
		if n != previous:
			options.append(n)
	if options.is_empty():
		if neighbors[current].is_empty():
			return current
		return previous
	return options[rng.randi_range(0, options.size() - 1)]
