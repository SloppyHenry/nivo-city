class_name ServerStreets
extends RefCounted
## Streets of the dedicated server: network, lamps and the surface wheels stand on, at the
## same heights as in the players' games. On a map with terrain they follow it the way the
## game does it ([BuildTerrain], [RoadExact]). Nothing is drawn here, so markings, materials
## and meshes are left out. Finished results come from the disk cache ([PlanCache]).

const KIND := "serverstrassen"

## Network and plan at the heights of the map file; the game plans lamps and street furniture
## on them, before the terrain comes in.
var flat_graph: StreetGraph
var flat_plan: StreetPlanData
## Network and plan on the terrain; without terrain the same objects.
var graph: StreetGraph
var plan: StreetPlanData
var lamps: LampLayout
## Label of [constant RoadHeight.LABELS] -> [StreetMesher.Surface].
var surfaces := {}
## Terrain beside the streets ([HeightField]), or flat.
var ground := GroundHeight.new()


## Streets of the active map; [param terrain] false leaves its terrain out.
static func create(plan_path: String, terrain := true) -> ServerStreets:
	var out := ServerStreets.new()
	out.flat_plan = StreetPlanData.load_file(plan_path, out.ground)
	out.plan = out.flat_plan
	var map := MapSource.map_for(plan_path)
	if terrain and map != null and not map.terrain.is_empty():
		out._follow(map)
	var key := PlanCache.street_key(plan_path) + str(out.is_lifted())
	if not out._decode(PlanCache.read(PlanCache.active_map(), key, KIND)):
		out._build()
		PlanCache.write(PlanCache.active_map(), key, out._encode(), KIND)
	out.graph = out.flat_graph
	if out.is_lifted():
		out.graph = GraphHeights.patched(out.flat_graph, out.plan)
	out.graph.stops = out.plan.stops  # taxi stands; neither cache nor copy keeps them
	return out


## Whether terrain or stored profiles move the streets away from the heights of the file.
func is_lifted() -> bool:
	return plan != flat_plan


func _follow(map: MapData) -> void:
	var follow := TerrainFollow.new()
	follow.set_field(TerrainCodec.decode(map.terrain))
	if not follow.active and not TerrainFollow.has_fixed(flat_plan):
		return
	if follow.active:
		ground = follow.field
	plan = MapPlan.to_plan(map, ground)
	follow.apply(plan)


func _build() -> void:
	flat_graph = StreetGraph.build(flat_plan)
	lamps = GraphLampLayout.build(flat_graph)
	var net := StreetGraph.build(plan) if is_lifted() else flat_graph
	surfaces = RoadSurfaces.build_drive(plan, net, ground)


func _encode() -> Dictionary:
	var rows := {}
	for label: String in surfaces:
		var s: StreetMesher.Surface = surfaces[label]
		rows[label] = [s.verts, s.indices]
	return {
		"s": rows, "g": GraphCodec.encode_graph(flat_graph), "l": GraphCodec.encode_lamps(lamps)
	}


## false for missing or invalid data.
func _decode(data: Dictionary) -> bool:
	if not data.get("s") is Dictionary:
		return false
	flat_graph = GraphCodec.decode_graph(data.get("g", {}))
	lamps = GraphCodec.decode_lamps(data.get("l", {}))
	if flat_graph == null or lamps == null:
		return false
	for label: String in data["s"]:
		var row: Array = data["s"][label]
		var s := StreetMesher.Surface.new()
		s.verts = row[0]
		s.indices = row[1]
		s.tris = s.indices.size() / 3
		surfaces[label] = s
	return true
