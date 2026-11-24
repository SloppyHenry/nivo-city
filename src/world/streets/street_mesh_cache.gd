class_name StreetMeshCache
extends RefCounted
## Plattencache für die Straßenflächen (Mesher + Markierungen) je Karte.
## Schlüssel wie beim [PlanCache] (Karte, Plan-Dateien, Quelltext der Straßen);
## bei Treffer entfällt das teure Meshing beim Warmstart.

const KIND := "streets"
## Reihenfolge der Flächen in der Datei.
const NAMES: Array[String] = ["asphalt", "sidewalk", "curb", "white", "yellow", "median"]


## Flächen nach Namen aus [member NAMES]; geladen oder neu gebaut und gespeichert.
static func load_or_build(
	graph: StreetGraph, plan: StreetPlanData, plan_path: String
) -> Dictionary:
	var key := PlanCache.key_for(plan_path)
	var hit := _decode(PlanCache.read(PlanCache.active_map(), key, KIND))
	if not hit.is_empty():
		return hit
	var meshes := StreetMesher.build(graph, plan)
	var marks := StreetMarkings.build(graph, plan)
	var out := {
		"asphalt": meshes.asphalt,
		"sidewalk": meshes.sidewalk,
		"curb": meshes.curb,
		"white": marks.white,
		"yellow": marks.yellow,
		"median": marks.median,
	}
	PlanCache.write(PlanCache.active_map(), key, _encode(out), KIND)
	return out


static func _encode(surfs: Dictionary) -> Dictionary:
	var rows: Array = []
	for n: String in NAMES:
		var s: StreetMesher.Surface = surfs[n]
		rows.append([s.verts, s.uvs, s.indices, s.tris])
	return {"s": rows}


## Leer bei fehlenden oder ungültigen Daten.
static func _decode(data: Dictionary) -> Dictionary:
	var rows: Variant = data.get("s")
	if not (rows is Array and (rows as Array).size() == NAMES.size()):
		return {}
	var out := {}
	for i: int in NAMES.size():
		var r: Variant = rows[i]
		if not (r is Array and (r as Array).size() == 4):
			return {}
		if not (
			r[0] is PackedVector3Array
			and r[1] is PackedVector2Array
			and r[2] is PackedInt32Array
			and r[3] is int
		):
			return {}
		var s := StreetMesher.Surface.new()
		s.verts = r[0]
		s.uvs = r[1]
		s.indices = r[2]
		s.tris = r[3]
		out[NAMES[i]] = s
	return out
