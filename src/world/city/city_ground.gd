class_name CityGround
extends RefCounted
## What lies between the streets (Rust `CityGroundNative`): paving between high-rises and on
## squares, a strip around the houses elsewhere, lawns in parks and yards. The same data tells
## [GrassField] where grass may grow. Part of the [CityPlan]; the map editor plans it anew.

const NATIVE := &"CityGroundNative"

## Like the constants in `native/rust/src/city_ground/plan.rs`.
enum Kind { WILD, LAWN, SLABS, GRAVEL, YARD }

## Half width kept free of grass along a track (m).
const TRACK_HALF := 2.0
## A green strip ends this far before the junction (m), like the median itself.
const STRIP_END := 2.0
## Rounded corners of junctions without a sidewalk reach this far beyond the lane (m).
const CORNER := 4.5

## Blocks: outline and [enum Kind].
var rings: Array[PackedVector2Array] = []
var bases := PackedByteArray()
## Outlines of whole street networks (between the blocks there is mown grass, no meadow).
var city: Array[PackedVector2Array] = []
## Paving around the houses: polygon and [enum Kind].
var paved: Array[PackedVector2Array] = []
var paved_kinds := PackedByteArray()
## Streets, paths and tracks: five floats each (a, b, half width).
var lines := PackedFloat32Array()
## Junctions up to the outer edge of their sidewalks: the rounded corners reach beyond the
## bands in [member lines].
var corners: Array[PackedVector2Array] = []
## Planted medians: six floats each (a, b, half width, height above the ground).
var strips := PackedFloat32Array()


## [param districts]: painted in the map ([member MapData.districts]), over the plan's areas.
static func plan(
	graph: StreetGraph,
	roads: StreetPlanData,
	blocks: Array[BlockFinder.Block],
	houses: Array[GlbPlacement],
	districts: Array[Dictionary] = []
) -> CityGround:
	var out := CityGround.new()
	if not ClassDB.class_exists(NATIVE):
		return out
	var names := PackedStringArray()
	var seen := {}
	for b: BlockFinder.Block in blocks:
		if b.ring.is_empty() or seen.has(b.ring):
			continue
		seen[b.ring] = true
		if b.outer:
			out.city.append(b.ring)
			continue
		out.rings.append(b.ring)
		names.append(HouseBlocks.quarter_of(b, districts))
	out._pave(names, houses)
	for court: PackedVector2Array in Forecourts.of(houses):
		out.paved.append(court)
		out.paved_kinds.append(Kind.SLABS)
	out._add_lines(graph, roads)
	out._add_corners(graph)
	out._add_strips(graph)
	return out


func _pave(names: PackedStringArray, houses: Array[GlbPlacement]) -> void:
	var feet: Array[PackedVector2Array] = []
	for p: GlbPlacement in houses:
		if p.footprint.size() >= 3:
			feet.append(p.footprint)
	var g: Dictionary = ClassDB.class_call_static(NATIVE, &"plan", rings, names, feet)
	bases = g["base"]
	var home: PackedInt32Array = g["home"]
	for i: int in feet.size():
		var at := home[i]
		if at < 0 or g["around"][at] == Kind.WILD:
			continue
		for poly: PackedVector2Array in Geometry2D.offset_polygon(feet[i], g["reach"][at]):
			paved.append(poly)
			paved_kinds.append(g["around"][at])


func _add_lines(graph: StreetGraph, roads: StreetPlanData) -> void:
	lines = BuildingSnap.pack(BuildingSnap.bands_of(graph))
	for e: StreetGraph.Edge in graph.edges:
		if StreetGraph.SIDEWALK_WIDTH[e.cls] > 0.0:
			continue
		for n: int in [e.a, e.b]:
			if graph.degree_of(n) > 1:
				var p := graph.nodes[n]
				lines.append_array(
					[p.x, p.z, p.x + 0.1, p.z, StreetGraph.road_half(e.cls) + CORNER]
				)
	for r: StreetPlanData.Poly in roads.roads:
		if not StreetGraph.GRAPH_CLASSES.has(r.cls):
			_add_line(r.points, StreetGraph.road_half(r.cls))
	for t: StreetPlanData.Poly in roads.tracks:
		_add_line(t.points, TRACK_HALF)


func _add_corners(graph: StreetGraph) -> void:
	for c: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for poly: PackedVector2Array in c.hull:
			if poly.size() >= 3:
				corners.append(poly)


func _add_line(points: Array[Vector3], half: float) -> void:
	for i: int in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		lines.append_array([a.x, a.z, b.x, b.z, half])


func _add_strips(graph: StreetGraph) -> void:
	var lift := StreetMesher.Y_OFFSET + StreetMarkings.MEDIAN_LIFT
	for sp: StreetSpans.Span in StreetSpans.all(graph):
		var e := graph.edges[sp.edge]
		if e.cls != StreetGraph.Class.BOULEVARD:
			continue
		var s := sp.s0 + STRIP_END + StreetMarkings.CROSS_ZONE
		var end := sp.s1 - STRIP_END - StreetMarkings.CROSS_ZONE
		while s < end - 1.0:
			var to := minf(s + StreetRules.MAX_RIBBON_SEG, end)
			var a: Vector3 = StreetSpans.frame_at(e, s, 0.0)[0]
			var b: Vector3 = StreetSpans.frame_at(e, to, 0.0)[0]
			strips.append_array([a.x, a.z, b.x, b.z, StreetMarkings.MEDIAN_HALF, lift])
			s = to


## The Rust side for [GrassField]: [param houses] and the areas drawn in the map's
## greenery ([param drawn], [GreeneryData]) included, nothing grows on [param lots]; null
## without the library.
func field(
	houses: Array[GlbPlacement], drawn: Array = [], lots: Array[PackedVector2Array] = []
) -> RefCounted:
	if not ClassDB.class_exists(NATIVE):
		return null
	var out := ClassDB.instantiate(NATIVE) as RefCounted
	for i: int in rings.size():
		out.call(&"add_block", rings[i], bases[i])
	for ring: PackedVector2Array in city:
		out.call(&"add_city", ring)
	out.call(&"add_lines", lines)
	var solid: Array[PackedVector2Array] = paved + corners
	solid.append_array(lots)
	for p: GlbPlacement in houses:
		if p.footprint.size() >= 3:
			solid.append(p.footprint)
	out.call(&"add_polys", solid)
	for i: int in range(0, strips.size(), 6):
		var a := Vector2(strips[i], strips[i + 1])
		var b := Vector2(strips[i + 2], strips[i + 3])
		out.call(&"add_strip", a, b, strips[i + 4], strips[i + 5])
	for area: Dictionary in drawn:
		var poly := GreeneryData.points_of(area)
		var ground := str(area.get("ground", "keiner"))
		if poly.size() >= 3 and ground != "keiner":
			out.call(&"add_drawn", poly, ground != "kies")
	return out


func encode() -> Dictionary:
	return {
		"rings": rings,
		"bases": bases,
		"city": city,
		"paved": paved,
		"kinds": paved_kinds,
		"lines": lines,
		"corners": corners,
		"strips": strips
	}


## null for invalid [param data].
static func decode(data: Variant) -> CityGround:
	if not data is Dictionary:
		return null
	var d := data as Dictionary
	for key: String in ["rings", "bases", "city", "paved", "kinds", "lines", "corners", "strips"]:
		if not d.has(key):
			return null
	var out := CityGround.new()
	out.rings.assign(d["rings"])
	out.bases = d["bases"]
	out.city.assign(d["city"])
	out.paved.assign(d["paved"])
	out.paved_kinds = d["kinds"]
	out.lines = d["lines"]
	out.corners.assign(d["corners"])
	out.strips = d["strips"]
	return out
