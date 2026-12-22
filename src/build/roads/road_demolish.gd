class_name RoadDemolish
extends RefCounted
## Streets in the central demolish tool ([HouseTool] "Abreißen"): finds the street under the
## pointer (roadway and sidewalk, bridges and tunnels included) and removes it through the
## street editor (own history step, partial rebuild). Pure map data plus [RoadEditor].

## Search radius for the nearest street in m (wider than the widest street band).
const SEARCH := 16.0

var editor: RoadEditor


## Street under [param pos]: {"seg", "line", "half"} or empty.
func hit(pos: Vector2) -> Dictionary:
	if editor == null or editor.map == null:
		return {}
	var near := RoadEdit.nearest_segment(editor.map, pos, SEARCH)
	if near.is_empty():
		return {}
	var seg: Dictionary = near["seg"]
	var half := StreetGraph.band_half(RoadRules.class_index(str(seg["class"])))
	if float(near["dist"]) > half + 0.5:
		return {}
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(editor.map))
	return {"seg": seg, "line": line, "half": half}


## Center line of the street [param h] (result of [method hit]) at its real height, so the
## red preview lies on the bridge or in the tunnel and not on the ground.
func path(h: Dictionary) -> Array[Vector3]:
	var at := editor.map.segments.find(h["seg"])
	if editor.plan != null:
		for r: StreetPlanData.Poly in editor.plan.roads:
			if r.seg == at and r.points.size() >= 2:
				return r.points
	var out: Array[Vector3] = []
	for q: Vector2 in h["line"] as PackedVector2Array:
		out.append(Vector3(q.x, editor.ground.height_at(q.x, q.y), q.y))
	return out


## Removes the street under [param pos]; the result of [method RoadEditor.apply] (empty if
## there was none).
func remove_at(pos: Vector2) -> Dictionary:
	var h := hit(pos)
	if h.is_empty():
		return {}
	var id := int(h["seg"]["id"])
	var map := editor.map
	return editor.apply(
		"Straße abreißen", func() -> Dictionary: return RoadEdit.remove_segment(map, id)
	)
