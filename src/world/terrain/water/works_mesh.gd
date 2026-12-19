class_name WorksMesh
extends RefCounted
## Generated geometry of the water structures (no models needed): wall face and crest of
## shore walls and quays, bollards and the glowing edge of a quay, the dam body with a walkable
## crest (optionally a road), and the water sheet of a harbour basin. Every surface is built in
## pieces of [constant PIECE] m so a modelled piece ([method model_path]) can replace it later.
## Heights are world heights minus [constant TerrainMesh.SINK] like the terrain.

## Length of one piece along a wall or dam in m.
const PIECE := 8.0
## Spacing of quay bollards and their size (w, h) in m.
const BOLLARD_GAP := 12.0
const BOLLARD := Vector2(0.45, 0.7)
## Crest width of walls (dam: 2 · `DAM_HALF` in Rust) and the road on a dam, in m.
const WALL_TOP := 1.0
const DAM_TOP := 8.0
const ROAD := 6.0
## Planned models per kind and piece length.
const MODEL := "res://resources/models/wasserbau/%s_%d.glb"


## Model for [param kind] ("mauer", "kai", "staumauer", "poller") and piece length, else "".
static func model_path(kind: String, length: int = 8) -> String:
	var p := MODEL % [kind, length]
	return p if ResourceLoader.exists(p) else ""


## Wall face and crest along [param w] (shore wall, quay; also the closed edges of a basin).
## Returns [stone surface (SurfaceTool), glow surface (SurfaceTool or null)].
static func wall(w: Dictionary) -> Array:
	var st := _tool()
	var glow: SurfaceTool = _tool() if str(w["art"]) != "mauer" else null
	var pts: PackedVector2Array = w["punkte"]
	var closed := str(w["art"]) == "becken"
	var open: PackedByteArray = w.get("offen", PackedByteArray())
	var top := float(w["krone"]) - TerrainMesh.SINK
	var foot := float(w["pegel"]) - float(w["tiefe"]) - 1.0 - TerrainMesh.SINK
	for i: int in pts.size() - (0 if closed else 1):
		if i < open.size() and open[i]:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		# Water side: basins inside the polygon, walls opposite the land side.
		var out := _water_dir(w, a, b)
		var n := ceili(a.distance_to(b) / PIECE)
		for k: int in n:
			var p := a.lerp(b, float(k) / n)
			var q := a.lerp(b, float(k + 1) / n)
			_face(st, p, q, out, top, foot)
			if glow != null:
				_strip(glow, p + out * 0.05, q + out * 0.05, top + 0.06, 0.25)
		if glow != null:
			_bollards(st, a, b, out, top)
	return [st, glow]


## Dam body from end to end following the ground, with crest walk, edge glow and road.
## Returns [stone, glow, road].
static func dam(w: Dictionary, f: HeightField) -> Array:
	var st := _tool()
	var glow := _tool()
	var road := _tool()
	var pts: PackedVector2Array = w["punkte"]
	var a := pts[0]
	var b := pts[1]
	var d := (b - a).normalized()
	var side := Vector2(-d.y, d.x) * DAM_TOP * 0.5
	var top := float(w["krone"]) - TerrainMesh.SINK
	var n := ceili(a.distance_to(b) / PIECE)
	for k: int in n:
		var p := a.lerp(b, float(k) / n)
		var q := a.lerp(b, float(k + 1) / n)
		var low := minf(f.height_at(p.x, p.y), f.height_at(q.x, q.y)) - 2.0 - TerrainMesh.SINK
		if low >= top:
			continue
		_quad(st, _v(p + side, top), _v(q + side, top), _v(q - side, top), _v(p - side, top), 1.0)
		_face(st, p + side, q + side, side.normalized(), top, low)
		_face(st, q - side, p - side, -side.normalized(), top, low)
		_strip(glow, p + side * 0.98, q + side * 0.98, top + 0.9, 0.12)
		_strip(glow, p - side * 0.98, q - side * 0.98, top + 0.9, 0.12)
		if bool(w.get("strasse", false)):
			_strip(road, p, q, top + 0.05, ROAD)
	return [st, glow, road]


## Water sheet of basin [param w] at its level (the terrain inside is dug below it).
static func basin_water(w: Dictionary) -> Array:
	var pts: PackedVector2Array = w["punkte"]
	var idx := Geometry2D.triangulate_polygon(pts)
	if idx.is_empty():
		return []
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for p: Vector2 in pts:
		verts.append(_v(p, float(w["pegel"]) - TerrainMesh.SINK))
		uvs.append(p)
		cols.append(Color(clampf(float(w["tiefe"]) / WaterMesh.DEEP, 0.0, 1.0), 0.0, 0.0))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	return a


static func _water_dir(w: Dictionary, a: Vector2, b: Vector2) -> Vector2:
	var d := (b - a).normalized()
	var left := Vector2(-d.y, d.x)
	if str(w["art"]) == "becken":
		var pts: PackedVector2Array = w["punkte"]
		var mid := (a + b) * 0.5
		return left if Geometry2D.is_point_in_polygon(mid + left * 0.5, pts) else -left
	return left * -float(w["seite"])


## Vertical face from [param top] down to [param foot] along p–q, facing [param out], plus the
## crest band of [constant WALL_TOP] behind it.
static func _face(
	st: SurfaceTool, p: Vector2, q: Vector2, out: Vector2, top: float, foot: float
) -> void:
	_quad(st, _v(p, top), _v(q, top), _v(q, foot), _v(p, foot), 0.62)
	var back := -out * WALL_TOP
	_quad(st, _v(p + back, top), _v(q + back, top), _v(q, top), _v(p, top), 0.9)


static func _bollards(st: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, top: float) -> void:
	var n := floori(a.distance_to(b) / BOLLARD_GAP)
	for k: int in n:
		var c := a.lerp(b, (k + 0.5) / maxf(n, 1.0)) - out * 0.8
		var s := BOLLARD.x * 0.5
		for e: Array in [
			[Vector2(-s, -s), Vector2(s, -s)],
			[Vector2(s, -s), Vector2(s, s)],
			[Vector2(s, s), Vector2(-s, s)],
			[Vector2(-s, s), Vector2(-s, -s)]
		]:
			var p: Vector2 = c + e[0]
			var q: Vector2 = c + e[1]
			_quad(st, _v(p, top + BOLLARD.y), _v(q, top + BOLLARD.y), _v(q, top), _v(p, top), 0.75)
		_quad(
			st,
			_v(c + Vector2(-s, -s), top + BOLLARD.y),
			_v(c + Vector2(s, -s), top + BOLLARD.y),
			_v(c + Vector2(s, s), top + BOLLARD.y),
			_v(c + Vector2(-s, s), top + BOLLARD.y),
			1.0
		)


## Flat band of [param width] along p–q at height [param y].
static func _strip(st: SurfaceTool, p: Vector2, q: Vector2, y: float, width: float) -> void:
	var d := (q - p).normalized()
	var s := Vector2(-d.y, d.x) * width * 0.5
	_quad(st, _v(p + s, y), _v(q + s, y), _v(q - s, y), _v(p - s, y), 1.0)


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade: float
) -> void:
	st.set_color(Color(shade, shade, shade))
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st
