class_name StreetSeamCheck
extends RefCounted
## Measures how cleanly the street surfaces fit together (Rust `StreetSeamsNative`):
## gaps and height steps at open edges, overlaps within a layer, roadway width swing and
## deviation, kinks of the roadway edge lines, sliver triangles and holes in the
## expected footprint. Each measure: [max, count above the limit, Vector2 position].
## Without the native library the result is empty.

const NATIVE := &"StreetSeamsNative"
## Order of the measures in [method line].
const NAMES: Array[String] = [
	"luecke",
	"stufe",
	"ueberlappung",
	"breite_schwankung",
	"breite_abweichung",
	"knick_grad",
	"splitter",
	"gehweg_loch",
]


static func active() -> bool:
	return ClassDB.class_exists(NATIVE)


## Measures [meshes] of [graph]; [extra]: further covering surfaces (plaza paving, decks).
static func run(graph: StreetGraph, meshes: StreetMesher.MeshSet, extra: Array = []) -> Dictionary:
	var was := StreetSweep.begin(graph, true)
	var out := _run(graph, meshes, extra)
	StreetSweep.finish(graph, was)
	return out


static func _run(graph: StreetGraph, meshes: StreetMesher.MeshSet, extra: Array) -> Dictionary:
	if not active():
		return {}
	var verts: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	var other := StreetMesher.Surface.new()
	for s: StreetMesher.Surface in extra:
		StreetMesher._append(other, s)
	for s: StreetMesher.Surface in [meshes.asphalt, meshes.curb, meshes.sidewalk, other]:
		verts.append(s.verts)
		indices.append(s.indices)
	var pts: Array[PackedVector3Array] = []
	var info := PackedFloat64Array()
	_lines(graph, pts, info)
	var hulls: Array[PackedVector2Array] = []
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for h: PackedVector2Array in cl.hull:
			hulls.append(h)
	return ClassDB.class_call_static(NATIVE, &"measure", verts, indices, pts, info, hulls)


## Center lines with their ribbon and sidewalk ranges outside the junction areas.
static func _lines(
	graph: StreetGraph, pts: Array[PackedVector3Array], info: PackedFloat64Array
) -> void:
	var jd := StreetJunction.junction_data(graph)
	var gone := (
		StreetSweep.no_ribbon(graph)
		if StreetSweep.active(graph)
		else StreetJunction.absorbed(graph)
	)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if gone.has(i) or e.points.size() < 2:
			continue
		var len := StreetMesher.path_length(e.points)
		pts.append(PackedVector3Array(e.points))
		info.append(StreetGraph.road_half(e.cls))
		info.append(StreetGraph.band_half(e.cls))
		info.append(StreetMesher._cut(jd, "pull_sw", e.a, i))
		info.append(len - StreetMesher._cut(jd, "pull_sw", e.b, i))
		info.append(StreetMesher._cut(jd, "pull_sw", e.a, i))
		info.append(len - StreetMesher._cut(jd, "pull_sw", e.b, i))


## One line of text: "name=max (count)" per measure.
static func line(res: Dictionary) -> String:
	var parts: PackedStringArray = []
	for n: String in NAMES:
		var row: Array = res.get(n, [0.0, 0, Vector2.ZERO])
		parts.append("%s=%.3f(%d)" % [n, row[0], row[1]])
	return " ".join(parts)


## True if no gap, step or overlap above 1 cm, no sliver and no hole.
static func clean(res: Dictionary) -> bool:
	for n: String in ["luecke", "stufe", "ueberlappung", "splitter", "gehweg_loch"]:
		if int(res.get(n, [0.0, 1])[1]) > 0:
			return false
	return true
