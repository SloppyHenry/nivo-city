class_name StreetMeshCache
extends RefCounted
## Disk cache per map for the street graph, street surfaces (mesher +
## markings) and lamp layout.
## Key: [method PlanCache.street_key] (street part of the map, plan files);
## on a hit the expensive meshing is skipped on a warm start.

const KIND := "streets"
## Order of the surfaces in the file.
const NAMES: Array[String] = [
	"asphalt",
	"sidewalk",
	"curb",
	"white",
	"yellow",
	"median",
	"deck",
	"bridge_glow",
	"bed",
	"sleeper",
	"rail",
	"track_glow",
]


## Surfaces by name from [member NAMES] plus "graph" ([StreetGraph]) and
## "lamps" ([LampLayout]); loaded, or newly built and saved.
static func load_or_build(
	plan: StreetPlanData, plan_path: String, ground: GroundHeight
) -> Dictionary:
	var key := PlanCache.street_key(plan_path)
	var hit := _decode(PlanCache.read(PlanCache.active_map(), key, KIND))
	if not hit.is_empty():
		return hit
	var out := build_fresh(plan, ground)
	PlanCache.write(PlanCache.active_map(), key, _encode(out), KIND)
	return out


## Without cache: graph, surfaces (streets, bridges, tracks) and lamps from scratch.
static func build_fresh(plan: StreetPlanData, ground: GroundHeight) -> Dictionary:
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var marks := StreetMarkings.build(graph, plan)
	var bridge := BridgeMesher.build(graph, ground, plan.kind_index)
	BridgeDecks.add_all(plan, ground, meshes.asphalt, bridge["deck"], bridge["glow"])
	var track := TrackMesher.build(plan)
	return {
		"deck": bridge["deck"],
		"bridge_glow": bridge["glow"],
		"bed": track["bed"],
		"sleeper": track["sleeper"],
		"rail": track["rail"],
		"track_glow": track["glow"],
		"asphalt": meshes.asphalt,
		"sidewalk": meshes.sidewalk,
		"curb": meshes.curb,
		"white": marks.white,
		"yellow": marks.yellow,
		"median": marks.median,
		"graph": graph,
		"lamps": GraphLampLayout.build(graph),
	}


static func _encode(surfs: Dictionary) -> Dictionary:
	var rows: Array = []
	for n: String in NAMES:
		var s: StreetMesher.Surface = surfs[n]
		rows.append([s.verts, s.uvs, s.indices, s.tris, TerrainMesh.normals(s.verts, s.indices)])
	return {
		"s": rows,
		"g": GraphCodec.encode_graph(surfs["graph"]),
		"l": GraphCodec.encode_lamps(surfs["lamps"]),
	}


## Empty for missing or invalid data.
static func _decode(data: Dictionary) -> Dictionary:
	var rows: Variant = data.get("s")
	if not (rows is Array and (rows as Array).size() == NAMES.size()):
		return {}
	var out := {}
	for i: int in NAMES.size():
		var r: Variant = rows[i]
		if not (r is Array and (r as Array).size() == 5):
			return {}
		if not (
			r[0] is PackedVector3Array
			and r[1] is PackedVector2Array
			and r[2] is PackedInt32Array
			and r[3] is int
			and r[4] is PackedVector3Array
		):
			return {}
		var s := StreetMesher.Surface.new()
		s.verts = r[0]
		s.uvs = r[1]
		s.indices = r[2]
		s.tris = r[3]
		s.normals = r[4]
		out[NAMES[i]] = s
	var g: StreetGraph = GraphCodec.decode_graph(data.get("g", {}))
	var l: LampLayout = GraphCodec.decode_lamps(data.get("l", {}))
	if g == null or l == null:
		return {}
	out["graph"] = g
	out["lamps"] = l
	return out
