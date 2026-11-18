class_name BlockBuildingPlanner
extends RefCounted
## Setzt GLB-Stadtgebäude auf die normalen Blöcke (nicht Insel, nicht Rand):
## erst die Wahrzeichen des Gebiets (größte Blöcke zuerst), dann reihum an
## jeder Blockkante Gebäude mit der Front zur Straße. Ein Gebäude wird nur
## gesetzt, wenn sein Grundriss (Rechteck aus der Modell-AABB, Blender-xy)
## ganz im Blockpolygon liegt (Block = bis Gehweg-Hinterkante) und nichts
## anderes schneidet. Auswahl deterministisch aus [param seed].
## Rein: Grundrisse kommen als Daten, keine Nodes.

## Modelle je Gebiet ("gruppe/modell"); Gebiete ohne Eintrag bleiben leer.
const AREA_MODELS: Dictionary = {
	"TÜRMEVIERTEL":
	[
		"hochhaeuser/artdeco",
		"hochhaeuser/buero_glas",
		"hochhaeuser/hotel_neon",
		"hochhaeuser/podium",
		"hochhaeuser/schlank",
		"hochhaeuser/versetzt",
		"hochhaeuser/wohnturm",
		"stadtbauten/kaufhaus",
	],
	"KULTURMEILE":
	[
		"stadtbauten/kino",
		"stadtbauten/altbau_eck",
		"stadtbauten/gruenderzeit",
		"stadtbauten/diner",
		"stadtbauten/buero_mittel",
	],
	"ALTSTADT":
	[
		"haeuser/stadthaus_laden",
		"haeuser/stadthaus_wohnen",
		"stadtbauten/altbau_eck",
		"stadtbauten/gruenderzeit",
	],
	"WERKVIERTEL":
	[
		"stadtbauten/lagerhalle",
		"stadtbauten/supermarkt",
		"stadtbauten/parkhaus",
		"stadtbauten/tankstelle",
		"stadtbauten/buero_mittel",
	],
	"BAHNHOFSVIERTEL":
	[
		"hochhaeuser/hotel_neon",
		"stadtbauten/buero_mittel",
		"stadtbauten/kaufhaus",
		"stadtbauten/diner",
		"haeuser/stadthaus_laden",
		"stadtbauten/parkhaus",
	],
}
## Wahrzeichen je Gebiet, je eines (lage_gebiet aus den GLBs). Oper und
## Rathaus stehen im Kulturforum (Großblock an der Kulturmeile, Mitte im
## Türmeviertel-Rechteck).
const LANDMARKS: Dictionary = {
	"KULTURMEILE": ["wahrzeichen/museum", "wahrzeichen/konzerthaus", "wahrzeichen/bibliothek"],
	"TÜRMEVIERTEL": ["wahrzeichen/oper", "wahrzeichen/rathaus"],
}
## Wahrzeichen an festen Stellen außerhalb von Blöcken: Mitte (xz), Blickrichtung
## der Front, Gebiet, Anzahl, Versatz je weiterem Stück. Der Hauptbahnhof steht
## am Gleisvorfeld südlich des Bahnhofsplatzes (0, 282; Radius 18 m) und schaut
## auf den Platz; dahinter 8 Bahnsteig-Module à 20 m nach Süden (Gleise in der
## Vorlage auf `gleise_x_m` des Moduls).
const FIXED: Dictionary = {
	"wahrzeichen/hauptbahnhof":
	[Vector2(0, 330), Vector2(0, -1), "BAHNHOFSVIERTEL", 1, Vector2.ZERO],
	"wahrzeichen/bahnsteige":
	[Vector2(0, 366.5), Vector2(0, -1), "BAHNHOFSVIERTEL", 8, Vector2(0, 20)],
}
## Höchstens so oft je Block (Einzelbauten, die gereiht seltsam wirken).
const MAX_PER_BLOCK: Dictionary = {
	"stadtbauten/diner": 1,
	"stadtbauten/tankstelle": 1,
	"stadtbauten/kino": 1,
	"stadtbauten/supermarkt": 2,
}
## Abstand zwischen Nachbargebäuden und Suchschritt entlang der Kante (m).
const GAP := 1.0
const STEP := 2.0
## Kürzere Blockkanten bekommen keine Gebäude.
const MIN_EDGE := 6.0
const TOL_AREA := 0.5
## Innenringe ab dieser Blockfläche (m²), Versatz je Ring (m), Zahl der Ringe.
const INNER_MIN_AREA := 4000.0
const INNER_STEP := 22.0
const INNER_RINGS := 3


## [rects]: "gruppe/modell" -> Rect2 des Grundrisses in Godot-lokal xz
## (position = min x/z). [avoid]: Flächen ohne Gebäude (Plätze).
static func plan(
	blocks: Array[BlockFinder.Block], rects: Dictionary, avoid: Array[PackedVector2Array], seed: int
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var usable := _usable(blocks)
	_place_fixed(rects, avoid, out)
	_place_landmarks(usable, rects, avoid, out)
	var taken: Array[PackedVector2Array] = avoid.duplicate()
	for p: GlbPlacement in out:
		taken.append(p.footprint)
	for i: int in usable.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = seed + i * 7919
		_fill_block(usable[i], rects, taken, rng, out)
		for ring: BlockFinder.Block in BlockRings.inner(
			usable[i], INNER_MIN_AREA, INNER_STEP, INNER_RINGS
		):
			_fill_block(ring, rects, taken, rng, out)
	return out


## Blöcke mit Gebietsliste, ohne Inseln und Rand; größte zuerst.
static func _usable(blocks: Array[BlockFinder.Block]) -> Array[BlockFinder.Block]:
	var out: Array[BlockFinder.Block] = []
	for b: BlockFinder.Block in blocks:
		if not b.outer and b.island.is_empty() and AREA_MODELS.has(b.area_name):
			out.append(b)
	out.sort_custom(
		func(a: BlockFinder.Block, c: BlockFinder.Block) -> bool: return a.area > c.area
	)
	return out


static func _place_landmarks(
	blocks: Array[BlockFinder.Block],
	rects: Dictionary,
	avoid: Array[PackedVector2Array],
	out: Array[GlbPlacement]
) -> void:
	for area: String in LANDMARKS:
		for key: String in LANDMARKS[area]:
			if not rects.has(key):
				continue
			for b: BlockFinder.Block in blocks:
				if b.area_name != area:
					continue
				var taken: Array[PackedVector2Array] = avoid.duplicate()
				for p: GlbPlacement in out:
					taken.append(p.footprint)
				var p := _first_fit_on_block(b, key, rects[key], taken)
				if p != null:
					out.append(p)
					break


static func _place_fixed(
	rects: Dictionary, avoid: Array[PackedVector2Array], out: Array[GlbPlacement]
) -> void:
	for key: String in FIXED:
		if not rects.has(key):
			continue
		var spot: Array = FIXED[key]
		for k: int in int(spot[3]):
			var c: Vector2 = spot[0] + (spot[4] as Vector2) * k
			var p := place_at(key, rects[key], c, spot[1], spot[2])
			if not GlbPlacement.overlaps(p.footprint, avoid):
				out.append(p)


## Gebäude [key] mit Grundrissmitte bei [center], Front in Richtung [forward].
static func place_at(
	key: String, rect: Rect2, center: Vector2, forward: Vector2, area: String
) -> GlbPlacement:
	var right := Vector2(-forward.y, forward.x)
	var c := rect.get_center()
	var origin := center - right * c.x + forward * c.y
	var xf := GlbPlacement.frame(origin, right, forward, 0.0)
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	p.footprint = GlbPlacement.polygon_to_world(xf, rect_to_blender(rect))
	p.area_name = area
	return p


static func _first_fit_on_block(
	b: BlockFinder.Block, key: String, rect: Rect2, taken: Array[PackedVector2Array]
) -> GlbPlacement:
	for i: int in b.polygon.size():
		var edge := _edge(b.polygon, i)
		var s := 0.0
		while s + rect.size.x <= edge[2]:
			var p := _try(b, key, rect, edge, s, taken)
			if p != null:
				return p
			s += STEP
	return null


static func _fill_block(
	b: BlockFinder.Block,
	rects: Dictionary,
	taken: Array[PackedVector2Array],
	rng: RandomNumberGenerator,
	out: Array[GlbPlacement]
) -> void:
	var models: Array = AREA_MODELS[b.area_name].filter(
		func(k: String) -> bool: return rects.has(k)
	)
	if models.is_empty():
		return
	var used := {}
	for i: int in b.polygon.size():
		var edge := _edge(b.polygon, i)
		var s := 0.0
		var last := ""
		while s < edge[2] - MIN_EDGE:
			var pool := models.filter(
				func(k: String) -> bool:
					return k != last and int(used.get(k, 0)) < int(MAX_PER_BLOCK.get(k, 999))
			)
			var p := _try_models(b, pool, rects, edge, s, taken, rng.randi())
			if p == null:
				s += STEP
				continue
			out.append(p)
			taken.append(p.footprint)
			last = p.group + "/" + p.model
			used[last] = int(used.get(last, 0)) + 1
			s += (rects[last] as Rect2).size.x + GAP


static func _try_models(
	b: BlockFinder.Block,
	models: Array,
	rects: Dictionary,
	edge: Array,
	s: float,
	taken: Array[PackedVector2Array],
	pick: int
) -> GlbPlacement:
	for k: int in models.size():
		var key: String = models[(pick + k) % models.size()]
		var p := _try(b, key, rects[key], edge, s, taken)
		if p != null:
			return p
	return null


## Kante [i] als [start, e, länge, n] (n zeigt ins Blockinnere).
static func _edge(poly: PackedVector2Array, i: int) -> Array:
	var a := poly[i]
	var c := poly[(i + 1) % poly.size()]
	var e := (c - a).normalized()
	var n := Vector2(-e.y, e.x)
	if not Geometry2D.is_point_in_polygon((a + c) * 0.5 + n * 0.5, poly):
		n = -n
	return [a, e, a.distance_to(c), n]


## Gebäude [key] mit linker Kante bei [s] auf der Kante; Front zur Straße.
static func _try(
	b: BlockFinder.Block,
	key: String,
	rect: Rect2,
	edge: Array,
	s: float,
	taken: Array[PackedVector2Array]
) -> GlbPlacement:
	if s + rect.size.x > edge[2] + 0.01:
		return null
	var n: Vector2 = edge[3]
	var forward := -n
	var right := Vector2(-forward.y, forward.x)
	var along: Vector2 = edge[0] + (edge[1] as Vector2) * s
	if right.dot(edge[1]) < 0.0:
		along += (edge[1] as Vector2) * rect.size.x
	var origin := along - right * rect.position.x - n * rect.position.y
	var xf := GlbPlacement.frame(origin, right, forward, b.base_height)
	var world := GlbPlacement.polygon_to_world(xf, rect_to_blender(rect))
	if GlbPlacement.outside_area(world, b.polygon) > TOL_AREA:
		return null
	if GlbPlacement.overlaps(world, taken):
		return null
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	p.footprint = world
	p.area_name = b.area_name
	return p


## Godot-lokales Rechteck (xz) als Blender-xy-Polygon (y = −z).
static func rect_to_blender(r: Rect2) -> PackedVector2Array:
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	return PackedVector2Array(
		[Vector2(x0, -z0), Vector2(x1, -z0), Vector2(x1, -z1), Vector2(x0, -z1)]
	)
