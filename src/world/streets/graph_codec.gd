class_name GraphCodec
extends RefCounted
## Converts [StreetGraph] and [LampLayout] into plain Variant data (for the
## disk cache) and back. Invalid data gives null.


## Graph as a dictionary of packed arrays.
static func encode_graph(g: StreetGraph) -> Dictionary:
	var edges: Array = []
	for e: StreetGraph.Edge in g.edges:
		edges.append([e.a, e.b, e.cls, PackedVector3Array(e.points)])
	return {
		"n": PackedVector3Array(g.nodes),
		"e": edges,
		"cul": g.cul_nodes.duplicate(),
		"anc": g.anchored_ends.duplicate(),
		"nc": g.node_classes.duplicate(true),
	}


## Graph from [method encode_graph].
static func decode_graph(d: Dictionary) -> StreetGraph:
	if not (d.get("n") is PackedVector3Array and d.get("e") is Array):
		return null
	if not (d.get("cul") is Dictionary and d.get("anc") is Dictionary and d.get("nc") is Array):
		return null
	var g := StreetGraph.new()
	for p: Vector3 in d["n"] as PackedVector3Array:
		g.nodes.append(p)
	for r: Variant in d["e"]:
		if not (r is Array and (r as Array).size() == 4 and r[3] is PackedVector3Array):
			return null
		var e := StreetGraph.Edge.new()
		e.a = r[0]
		e.b = r[1]
		e.cls = r[2]
		for p: Vector3 in r[3] as PackedVector3Array:
			e.points.append(p)
		g.edges.append(e)
	g.cul_nodes = d["cul"]
	g.anchored_ends = d["anc"]
	for c: Variant in d["nc"]:
		if not c is PackedInt32Array:
			return null
		g.node_classes.append(c)
	return g


## Lamps as a dictionary (color and warm/cool follow from the order).
static func encode_lamps(l: LampLayout) -> Dictionary:
	var kinds := PackedInt32Array()
	for k: LampLayout.Kind in l.kinds:
		kinds.append(k)
	return {
		"p": PackedVector3Array(l.positions),
		"f": PackedVector3Array(l.facings),
		"k": kinds,
		"l": PackedVector3Array(l.lies),
	}


static func decode_lamps(d: Dictionary) -> LampLayout:
	if not (
		d.get("p") is PackedVector3Array
		and d.get("f") is PackedVector3Array
		and d.get("k") is PackedInt32Array
		and d.get("l") is PackedVector3Array
	):
		return null
	var p: PackedVector3Array = d["p"]
	var f: PackedVector3Array = d["f"]
	var k: PackedInt32Array = d["k"]
	var lies: PackedVector3Array = d["l"]
	if f.size() != p.size() or k.size() != p.size() or lies.size() != p.size():
		return null
	var out := LampLayout.new()
	for i: int in p.size():
		out.add(p[i], f[i], k[i] as LampLayout.Kind, lies[i])
	return out
