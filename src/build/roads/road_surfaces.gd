class_name RoadSurfaces
extends RefCounted
## All street surfaces of a plan as label → [StreetMesher.Surface].
## The same calls as [StreetBuilder.build], but without nodes and materials,
## so the build mode can build per partial plan (window around a change).
## The labels match the names of the [StreetBuilder] children.

## Park path classes with labels.
const PATH_LABELS: Dictionary = {
	StreetGraph.Class.FOOTPATH: "Parkweg",
	StreetGraph.Class.GRAVEL: "Schotterweg",
	StreetGraph.Class.FOREST: "Waldweg",
}
const TRACK_KEYS: Array[String] = ["bed", "sleeper", "rail"]


## All surfaces for [plan] and its graph [graph]; only non-empty entries.
static func build_all(
	plan: StreetPlanData, graph: StreetGraph, ground: GroundHeight, focus: Rect2 = Rect2()
) -> Dictionary:
	var out := {}
	var meshes := StreetMesher.build(graph, plan, focus)
	var marks := StreetMarkings.build(graph, plan)
	var plazas := StreetPlazas.build(graph, plan)
	_put(out, "Asphalt", meshes.asphalt)
	_put(out, StreetCovers.LABEL, StreetCovers.build(graph))
	_put(out, "Gehweg", meshes.sidewalk)
	_put(out, "Kantstein", meshes.curb)
	_put(out, "MarkierungWeiss", marks.white)
	_put(out, "MarkierungGelb", marks.yellow)
	_put(out, "Mittelstreifen", marks.median)
	_put(out, "Pflaster", plazas.paved)
	var paths := PathMesher.build(plan)
	for cls: int in PATH_LABELS:
		_put(out, str(PATH_LABELS[cls]), paths[cls]["surface"])
		_put(out, str(PATH_LABELS[cls]) + "Licht", paths[cls]["glow"])
	var st := StairsMesher.build(plan)
	_put(out, "Treppe", st["surface"])
	_put(out, "TreppeLicht", st["glow"])
	var br := BridgeMesher.build(graph, ground, plan.kind_index)
	BridgeDecks.add_all(plan, ground, meshes.asphalt, br["deck"], br["glow"])
	_put(out, "Bruecke", br["deck"])
	_put(out, "BrueckeLicht", br["glow"])
	var tn := TunnelMesher.build(plan.kind_index, ground)
	for k: int in TunnelLooks.LABELS.size():
		_put(out, TunnelLooks.LABELS[k], tn[["tube", "light", "portal", "portal_light"][k]])
	var tr := TrackMesher.build(plan)
	for k: String in TRACK_KEYS:
		_put(out, "Gleis_" + k, tr[k])
	_put(out, "GleisLicht", tr["glow"])
	return out


## Only the surfaces wheels stand on ([constant RoadHeight.LABELS]): for the dedicated server.
static func build_drive(
	plan: StreetPlanData, graph: StreetGraph, ground: GroundHeight
) -> Dictionary:
	var out := {}
	var meshes := StreetMesher.build(graph, plan)
	var unseen := StreetMesher.Surface.new()
	BridgeDecks.add_all(plan, ground, meshes.asphalt, unseen, unseen)
	_put(out, "Asphalt", meshes.asphalt)
	_put(out, "Gehweg", meshes.sidewalk)
	_put(out, "Kantstein", meshes.curb)
	_put(out, "Pflaster", StreetPlazas.build(graph, plan).paved)
	return out


## Builds graph and surfaces for a plan in one go.
static func build_plan(
	plan: StreetPlanData, ground: GroundHeight, focus: Rect2 = Rect2()
) -> Dictionary:
	return build_all(plan, StreetGraph.build(plan), ground, focus)


static func _put(out: Dictionary, label: String, surf: StreetMesher.Surface) -> void:
	if surf != null and surf.tris > 0:
		out[label] = surf


## Sum of the triangle areas (xz) of a surface in m².
static func area_of(surf: StreetMesher.Surface) -> float:
	var sum := 0.0
	var v := surf.verts
	for t in range(0, surf.indices.size(), 3):
		var a := v[surf.indices[t]]
		var b := v[surf.indices[t + 1]]
		var c := v[surf.indices[t + 2]]
		sum += absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
	return sum
