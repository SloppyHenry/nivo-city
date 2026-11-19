class_name SidewalkGraph
extends RefCounted
## Gehweg-Graph für Fußgänger: rein Geometrie, keine Nodes.
##
## Die Knoten liegen als [Vector2] in der xz-Ebene. Je Gehwegplatte werden
## vier Eckpunkte auf der Mittellinie angelegt und als Ring verbunden;
## Überwege verbinden zusätzlich die nächsten Knoten beiderseits der Fahrbahn.
## Der zu einem Überweg gehörende Index einer Kante wird in
## [code]_crossings[/code] abgelegt (Schlüssel [code]a * KEY_BASE + b[/code]
## mit a < b).
##
## Das Straßennetz liefert Gehwegplatten nur in Siedlungsgebieten, darum
## entstehen dort und nie Knoten am Außenrand der Region.

const KEY_BASE: int = 100000
const HALF: float = 0.5
## Spielraum über der Reichweite eines Überwegs: weiter entfernte Knoten werden
## nicht verbunden (Landkreuzungen ohne Gehweg bleiben frei).
const CROSS_SLACK: float = 2.5

## Knotenpunkte der Fußgängerwege.
var nodes: Array[Vector2] = []
## Nachbarschaft: Eintrag i ist [Array[int]] der Nachbarn von Knoten i.
var neighbors: Array = []
## Höhe des Bordsteins, in der die Figuren stehen.
var sidewalk_y: float = 0.0
## Überweg-Index je Kante, Schlüssel wie oben beschrieben.
var _crossings: Dictionary = {}


## Baut den Graphen aus dem Straßennetz (Platten-Ringe und Überwege).
static func build(network: RoadNetwork) -> SidewalkGraph:
	var graph := SidewalkGraph.new()
	graph.sidewalk_y = network.config.curb_height
	graph._build_rings(network)
	graph._build_crossings(network)
	return graph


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


## Vier Eckknoten je Platte auf deren Mittellinie, als Ring verbunden.
func _build_rings(network: RoadNetwork) -> void:
	var shrink: float = network.config.sidewalk_width * HALF
	for slab: Rect2 in network.sidewalk_slabs:
		var mid: Rect2 = slab.grow(-shrink)
		var base: int = nodes.size()
		_add_node(mid.position)
		_add_node(Vector2(mid.end.x, mid.position.y))
		_add_node(mid.end)
		_add_node(Vector2(mid.position.x, mid.end.y))
		_link(base, base + 1)
		_link(base + 1, base + 2)
		_link(base + 2, base + 3)
		_link(base + 3, base)


## Jeder Überweg verbindet die nächstliegenden Knoten beiderseits der Fahrbahn.
## Überwege an Landkreuzungen sind wirkungslos: dort fehlt der Gehweg, darum
## wird nur verbunden, wenn ein Knoten nahe genug liegt.
func _build_crossings(network: RoadNetwork) -> void:
	var sw: float = network.config.sidewalk_width * HALF
	for k: int in network.crosswalks.size():
		var cw: Rect2 = network.crosswalks[k]
		var c: Vector2 = cw.get_center()
		var a: int = -1
		var b: int = -1
		if network.crosswalk_axes[k] == RoadNetwork.Axis.NS:
			var reach_x: float = cw.size.x * HALF + sw
			a = _nearest(c + Vector2(-reach_x, 0.0), reach_x + CROSS_SLACK)
			b = _nearest(c + Vector2(reach_x, 0.0), reach_x + CROSS_SLACK)
		else:
			var reach_z: float = cw.size.y * HALF + sw
			a = _nearest(c + Vector2(0.0, -reach_z), reach_z + CROSS_SLACK)
			b = _nearest(c + Vector2(0.0, reach_z), reach_z + CROSS_SLACK)
		if a < 0 or a == b or b < 0:
			continue
		_link(a, b)
		_crossings[_key(a, b)] = k


## Neue Stadt (E4 S3.5): Knoten von außen anlegen ([GraphSidewalks]).
func add_node(point: Vector2) -> int:
	return _add_node(point)


## Neue Stadt: Kante a-b als Überweg [k] eintragen (verbindet beide Knoten).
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
