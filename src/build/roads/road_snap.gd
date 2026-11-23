class_name RoadSnap
extends RefCounted
## Einrasten beim Straßenbau (Vorbild Cities: Skylines), in dieser Reihenfolge:
## Knoten, Straße (Teilen der Kante), Hilfslinien (Verlängerung und Senkrechte der Straßen an
## ihren Enden), mit Umschalt 15°-Winkel, sonst Längen in 8-m-Schritten. Rein auf Kartendaten.

## Länge einer Stufe in m.
const LENGTH_STEP := 8.0
## Winkelstufe mit Umschalt in Grad.
const ANGLE_STEP := 15.0
## Hilfslinien nur für Knoten in dieser Nähe zum Zeiger in m.
const GUIDE_RANGE := 160.0


## Fangradius in m für die Kamerahöhe [height].
static func radius_for(height: float) -> float:
	return clampf(height * 0.025, 2.5, 12.0)


## Index der Hilfslinien: je Knoten {"pos", "dirs"} mit den Richtungen seiner Straßen
## (vom Knoten weg). Neu bauen, wenn sich das Netz ändert.
static func build_index(map: MapData) -> Array:
	var idx := MapGeometry.node_index(map)
	var dirs := {}
	for seg: Dictionary in map.segments:
		if not RoadEdit.KINDS.has(str(seg["kind"])):
			continue
		var line := MapGeometry.polyline(seg, idx)
		if line.size() < 2:
			continue
		_add_dir(dirs, int(seg["a"]), (line[1] - line[0]).normalized())
		var n := line.size()
		_add_dir(dirs, int(seg["b"]), (line[n - 2] - line[n - 1]).normalized())
	var out: Array = []
	for id: int in dirs:
		out.append({"pos": idx[id], "dirs": dirs[id]})
	return out


static func _add_dir(dirs: Dictionary, id: int, d: Vector2) -> void:
	if not dirs.has(id):
		dirs[id] = []
	(dirs[id] as Array).append(d)


## Eingerasteter Punkt für den Zeiger [raw]: {"pos", "kind", "node", "seg"}.
## [kind]: node, street, guide, angle, length oder free. [anchor]: letzter Punkt (null = keiner).
static func snap(
	map: MapData, index: Array, raw: Vector2, anchor: Variant, shift: bool, radius: float
) -> Dictionary:
	var node := RoadEdit.node_at(map, raw, radius)
	if node >= 0:
		return {"pos": RoadEdit.node_pos(map, node), "kind": "node", "node": node, "seg": -1}
	var hit := RoadEdit.nearest_segment(map, raw, radius * 0.8)
	if not hit.is_empty():
		var seg: Dictionary = hit["seg"]
		return {"pos": hit["pos"], "kind": "street", "node": -1, "seg": int(seg["id"])}
	var g: Variant = _guide(index, raw, radius * 0.7)
	if g != null:
		return {"pos": g, "kind": "guide", "node": -1, "seg": -1}
	if anchor != null:
		return _from_anchor(anchor as Vector2, raw, shift)
	return {"pos": raw, "kind": "free", "node": -1, "seg": -1}


## Nächster Punkt auf einer Hilfslinie (Verlängerung/Senkrechte) in [tol]; null ohne Treffer.
static func _guide(index: Array, raw: Vector2, tol: float) -> Variant:
	var best: Variant = null
	var best_d := tol
	for e: Dictionary in index:
		var pos: Vector2 = e["pos"]
		if pos.distance_to(raw) > GUIDE_RANGE:
			continue
		for d: Vector2 in e["dirs"]:
			for dir: Vector2 in [-d, d.orthogonal()]:
				var along := (raw - pos).dot(dir)
				if along < 4.0:
					continue
				var q := pos + dir * along
				var dist := q.distance_to(raw)
				if dist < best_d:
					best_d = dist
					best = q
	return best


static func _from_anchor(anchor: Vector2, raw: Vector2, shift: bool) -> Dictionary:
	var v := raw - anchor
	var len := v.length()
	if len < 0.5:
		return {"pos": raw, "kind": "free", "node": -1, "seg": -1}
	var ang := v.angle()
	if shift:
		ang = snappedf(ang, deg_to_rad(ANGLE_STEP))
	len = maxf(LENGTH_STEP, snappedf(len, LENGTH_STEP))
	var kind := "angle" if shift else "length"
	return {"pos": anchor + Vector2.from_angle(ang) * len, "kind": kind, "node": -1, "seg": -1}
