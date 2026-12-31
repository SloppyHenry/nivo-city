class_name MapCheckPack
extends RefCounted
## Packs a [MapData] and its terrain into flat arrays for the native map check
## (`MapCheckNative.run`, keys see `native/rust/src/map_check/mod.rs`). Main thread only:
## reads the map and the live height field.

## Segment flags (same bits as `input.rs`).
const DRIVABLE := 1
const CANAL_BRIDGE := 2
const BUILT_BRIDGE := 4
const BUILT_TUNNEL := 8
const PATH := 16
const RAIL := 32
const PROFILE := 64
## Reach of gates and turning circles for loose ends (m), like [constant MapDeadEnds.NEAR].
const ANCHOR_REACH := 30.0
## Half size of a building whose model is unknown (m).
const HOUSE_HALF := 5.0
## Native class of the tunnels; the tunnel rules run only where it exists.
const TUNNEL_CLASS := &"StreetKindNative"


static func pack(map: MapData, field: HeightField) -> Dictionary:
	var d := _streets(map)
	d["grades"] = PackedFloat32Array(grades(map))
	d["radii"] = PackedFloat32Array(StreetRules.MIN_CURVE_RADIUS)
	var anchors := PackedFloat32Array()
	for g: Dictionary in map.gates + map.cul_de_sacs:
		anchors.append_array([float(g.get("x", 0.0)), float(g.get("z", 0.0)), ANCHOR_REACH])
	d["anchors"] = anchors
	d["plazas"] = _plazas(map)
	d["houses"] = _houses(map)
	var stops := PackedFloat32Array()
	for s: Dictionary in map.stops:
		stops.append_array([float(s.get("x", 0.0)), float(s.get("z", 0.0))])
	d["stops"] = stops
	var ps := map.player_start
	d["start"] = PackedFloat32Array(
		[
			float(ps.get("x", 0.0)),
			float(ps.get("z", 0.0)),
			float(ps.get("rot", 0.0)),
			1.0 if bool(ps.get("gesetzt", false)) else 0.0
		]
	)
	d["canal"] = PackedFloat32Array(map.canal) if map.canal.size() == 4 else PackedFloat32Array()
	d["tunnels"] = ClassDB.class_exists(TUNNEL_CLASS)
	_areas(d, map)
	_water(d, field)
	return d


## Zones, no-go areas and every player start (`zones`, `blocked`, `starts`).
static func _areas(d: Dictionary, map: MapData) -> void:
	var zones: Array[PackedVector2Array] = []
	for z: Dictionary in map.zones:
		zones.append(MapZones.polygon(z))
	_polys(d, ["zones", "zone_counts"], zones)
	_polys(d, ["blocked", "blocked_counts"], MapPlaces.blocked_areas(map))
	var starts := PackedFloat32Array()
	for s: Dictionary in MapStarts.all(map):
		starts.append_array([float(s["x"]), float(s["z"])])
	d["starts"] = starts


static func _polys(d: Dictionary, keys: Array[String], polys: Array[PackedVector2Array]) -> void:
	var flat := PackedFloat32Array()
	var counts := PackedInt32Array()
	for poly: PackedVector2Array in polys:
		counts.append(poly.size())
		for v: Vector2 in poly:
			flat.append_array([v.x, v.y])
	d[keys[0]] = flat
	d[keys[1]] = counts


## Grade limit per class: [constant StreetGrades.MAX_GRADE] with the map's own limits on top.
static func grades(map: MapData) -> Array[float]:
	var out: Array[float] = StreetGrades.MAX_GRADE.duplicate()
	for i: int in mini(map.max_grade.size(), out.size()):
		if map.max_grade[i] > 0.0:
			out[i] = map.max_grade[i]
	return out


static func _streets(map: MapData) -> Dictionary:
	var ids := {}
	for i: int in map.nodes.size():
		ids[int(map.nodes[i]["id"])] = i
	var pts := PackedFloat32Array()
	var segs := PackedInt32Array()
	for seg: Dictionary in map.segments:
		var a: Variant = ids.get(int(seg.get("a", -1)))
		var b: Variant = ids.get(int(seg.get("b", -1)))
		if a == null or b == null:
			continue
		var line := _line(map.nodes[a], seg, map.nodes[b])
		var start := pts.size() / 3
		pts.append_array(line)
		var cls := int(
			StreetPlanData.CLASS_NAMES.get(str(seg.get("class", "")), StreetGraph.Class.GRID)
		)
		segs.append_array([start, line.size() / 3, cls, _flags(seg), a, b])
	return {"pts": pts, "segs": segs, "nodes": map.nodes.size()}


static func _flags(seg: Dictionary) -> int:
	var kind := str(seg.get("kind", ""))
	var f := 0
	if kind in ["strasse", "bruecke"]:
		f |= DRIVABLE
	if kind == "bruecke":
		f |= CANAL_BRIDGE
	if kind == "parkweg":
		f |= PATH
	if kind == "gleis":
		f |= RAIL
	var built := str(seg.get("bauart", ""))
	if built == "bruecke":
		f |= BUILT_BRIDGE
	elif built == "tunnel":
		f |= BUILT_TUNNEL
	if seg.get("profil") is Array and not (seg["profil"] as Array).is_empty():
		f |= PROFILE
	return f


## x, z, y per point from node a over the inner points to node b; heights from `profil`
## where the segment has one.
static func _line(na: Dictionary, seg: Dictionary, nb: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.append_array([float(na["x"]), float(na["z"]), float(na.get("y", 0.0))])
	for p: Array in seg.get("points", []):
		out.append_array([float(p[0]), float(p[1]), float(p[2]) if p.size() > 2 else 0.0])
	out.append_array([float(nb["x"]), float(nb["z"]), float(nb.get("y", 0.0))])
	var prof: Variant = seg.get("profil")
	if prof is Array and (prof as Array).size() >= 2:
		_apply_profile(out, prof as Array)
	return out


static func _apply_profile(line: PackedFloat32Array, prof: Array) -> void:
	var s := 0.0
	var k := 0
	for i: int in range(0, line.size(), 3):
		if i > 0:
			s += Vector2(line[i] - line[i - 3], line[i + 1] - line[i - 2]).length()
		while k + 2 < prof.size() and float(prof[k + 1][0]) < s:
			k += 1
		var e0: Array = prof[k]
		var e1: Array = prof[mini(k + 1, prof.size() - 1)]
		var span := float(e1[0]) - float(e0[0])
		var t := clampf((s - float(e0[0])) / span, 0.0, 1.0) if span > 1e-6 else 0.0
		line[i + 2] = lerpf(float(e0[1]), float(e1[1]), t)


static func _plazas(map: MapData) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for pl: Dictionary in map.plazas:
		var rx := float(pl.get("rx", 0.0))
		var ry := float(pl.get("ry", 0.0))
		if str(pl.get("kind", "")) == "rund" or rx <= 0.0:
			rx = maxf(float(pl.get("radius", 0.0)), 1.0)
			ry = rx
		var angle := deg_to_rad(float(pl.get("angle_deg", 0.0)))
		out.append_array([float(pl.get("x", 0.0)), float(pl.get("z", 0.0)), rx, ry, angle])
	return out


## Placed buildings; quays, cranes and container stacks are none and need no street.
static func _houses(map: MapData) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for h: Dictionary in map.buildings_placed:
		if HarbourModels.is_equipment(str(h.get("key", ""))):
			continue
		var half := Vector2(HOUSE_HALF, HOUSE_HALF)
		var m := BuildingMeta.entry(str(h.get("key", "")))
		if not m.is_empty():
			var box: AABB = m["aabb"]
			half = Vector2(box.size.x, box.size.z) * 0.5
		var x := float(h.get("x", 0.0))
		var z := float(h.get("z", 0.0))
		var turn := deg_to_rad(float(h.get("rot", 0.0)))
		if str(h.get("key", "")).begins_with(IslandPlanner.GROUP + "/") and not m.is_empty():
			var walls := _around(BuildingAssets.footprint(str(h["key"])))
			var at := Vector3(x, 0.0, z) + Basis(Vector3.UP, turn) * walls.get_center()
			x = at.x
			z = at.z
			half = Vector2(walls.size.x, walls.size.z) * 0.5
		out.append_array([x, z, turn, half.x, half.y])
	return out


## Box around the ground plan [param foot] in the model, without signs hanging over the street:
## the origin of a Broadway house is a corner, not its middle.
static func _around(foot: PackedVector2Array) -> AABB:
	var box := AABB()
	for i: int in foot.size():
		var p := GlbPlacement.polygon_to_world(Transform3D.IDENTITY, [foot[i]])[0]
		var at := Vector3(p.x, 0.0, p.y)
		box = AABB(at, Vector3.ZERO) if i == 0 else box.expand(at)
	return box


## Height field, sea cells, lakes and rivers of [param field]; nothing for a flat map.
static func _water(d: Dictionary, field: HeightField) -> void:
	if field == null:
		return
	var o := field.origin
	d["w_info"] = PackedFloat32Array([o.x, o.y, field.cell, field.cols, field.rows])
	d["w_heights"] = field.heights
	d["w_mask"] = field.water
	var lakes := PackedFloat32Array()
	for l: Dictionary in field.waters.lakes:
		var level := float(l["pegel"])
		for c: int in l["zellen"] as PackedInt32Array:
			lakes.append_array([float(c), level])
	d["w_lakes"] = lakes
	var rivers: Array[PackedFloat32Array] = []
	rivers.assign(field.waters.rivers)
	d["w_rivers"] = rivers
