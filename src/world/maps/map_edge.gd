class_name MapEdge
extends RefCounted
## How the world ends at the map border (key `rand`, feature `rand`, `docs/tech/MAP_FORMAT.md`):
## sea, mountains or a plain in haze. The terrain step ([method shape], Rust `MapEdgeNative`)
## changes only a strip along the border; the far scenery ([MapEdgeView]) and the soft border
## ([MapEdgeGuard]) follow from the kind. Without `rand` the map ends as before.

const KEY := "rand"
const NATIVE := &"MapEdgeNative"
## "" = as before (no strip, no scenery, no border).
const KINDS: Array[String] = ["", "meer", "berge", "dunst"]
const KIND_NAMES: Array[String] = ["Wie bisher", "Meer", "Berge", "Ebene mit Dunst"]
## Width of the strip the terrain step changes (m).
const WIDTH := 160.0
const MIN_WIDTH := 40.0
const MAX_WIDTH := 600.0
## Street ends closer than this to the border get an exit piece (m).
const EXIT_REACH := 120.0


## German error texts for a raw `rand` value; [] if fine or absent.
static func check(raw: Variant) -> Array[String]:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["rand: kein Wörterbuch"]
	var d: Dictionary = raw
	var err: Array[String] = []
	if not d.get("art") is String or not d["art"] in KINDS or str(d["art"]).is_empty():
		err.append("rand.art: nur meer, berge oder dunst")
	var w: Variant = d.get("breite", WIDTH)
	if not (w is float or w is int) or float(w) < MIN_WIDTH or float(w) > MAX_WIDTH:
		err.append("rand.breite: %d bis %d m" % [MIN_WIDTH, MAX_WIDTH])
	return err


## {art, breite} from [param raw]; art "" if absent or wrong.
static func sanitize(raw: Variant) -> Dictionary:
	var out := {"art": "", "breite": WIDTH}
	if raw is Dictionary and check(raw).is_empty():
		out["art"] = str((raw as Dictionary)["art"])
		out["breite"] = float((raw as Dictionary).get("breite", WIDTH))
	return out


## Kind of [param edge] ("" = as before).
static func kind(edge: Dictionary) -> String:
	return str(sanitize(edge)["art"])


## Map data for [param edge]: {} for "as before".
static func stored(edge: Dictionary) -> Dictionary:
	var e := sanitize(edge)
	return {} if str(e["art"]).is_empty() else e


## The terrain step: copy of the heights of [param field] with the border strip shaped for
## [param edge]; cells in [param locked] (streets) keep their height. Without the library or
## kind the heights stay. The caller records the old state for undo.
static func shape(
	field: HeightField, edge: Dictionary, locked: PackedByteArray, seed: int
) -> PackedFloat32Array:
	var e := sanitize(edge)
	if str(e["art"]).is_empty() or not ClassDB.class_exists(NATIVE):
		return field.heights.duplicate()
	var limits := Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT)
	var grid := Vector2i(field.cols, field.rows)
	var width := float(e["breite"])
	return ClassDB.class_call_static(
		NATIVE,
		&"shape",
		field.heights,
		grid,
		field.origin,
		field.cell,
		limits,
		locked,
		e["art"],
		width,
		seed
	)


## Soft border for position [param pos] and velocity [param vel] (xz) inside [param area]:
## {vel, pos, warn 0..1}. Without the library nothing is braked.
static func guard(area: Rect2, pos: Vector2, vel: Vector2) -> Dictionary:
	if not ClassDB.class_exists(NATIVE):
		return {"vel": vel, "pos": pos, "warn": 0.0}
	var r: PackedFloat32Array = ClassDB.class_call_static(NATIVE, &"guard", area, pos, vel)
	return {"vel": Vector2(r[0], r[1]), "pos": Vector2(r[2], r[3]), "warn": r[4]}


## Street exits: for every street end of [param map] near the border of [param area], the
## point on the border and the direction out: [{pos, dir}].
static func exits(map: MapData, area: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not ClassDB.class_exists(NATIVE):
		return out
	var ends := street_ends(map)
	var r: PackedFloat32Array = ClassDB.class_call_static(NATIVE, &"exits", area, ends, EXIT_REACH)
	for i: int in range(0, r.size() - 3, 4):
		out.append({"pos": Vector2(r[i], r[i + 1]), "dir": Vector2(r[i + 2], r[i + 3])})
	return out


## Dead ends of streets: [x, z, dx, dz] per end with the direction pointing out of the street.
static func street_ends(map: MapData) -> PackedFloat32Array:
	var pos := {}
	var degree := {}
	for n: Dictionary in map.nodes:
		pos[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	for s: Dictionary in map.segments:
		if str(s.get("kind", "strasse")) != "strasse":
			continue
		for k: String in ["a", "b"]:
			degree[int(s[k])] = int(degree.get(int(s[k]), 0)) + 1
	var out := PackedFloat32Array()
	for s: Dictionary in map.segments:
		if str(s.get("kind", "strasse")) != "strasse":
			continue
		var pts := _line(s, pos)
		if pts.size() < 2:
			continue
		for end: int in [0, 1]:
			var id := int(s["a"] if end == 0 else s["b"])
			if int(degree.get(id, 0)) != 1:
				continue
			var tip: Vector2 = pts[0] if end == 0 else pts[-1]
			var prev: Vector2 = pts[1] if end == 0 else pts[-2]
			var d := tip - prev
			out.append_array([tip.x, tip.y, d.x, d.y])
	return out


static func _line(s: Dictionary, pos: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not pos.has(int(s["a"])) or not pos.has(int(s["b"])):
		return out
	out.append(pos[int(s["a"])])
	for p: Variant in s.get("points", []):
		if p is Array and (p as Array).size() >= 2:
			out.append(Vector2(float(p[0]), float(p[1])))
	out.append(pos[int(s["b"])])
	return out
