class_name MapEdgeMesh
extends RefCounted
## Meshes of the far scenery beyond the map border ([MapEdgeView]): open sea, a mountain ring,
## a plain with a haze wall, and the street exits that run on into the distance.
## Pure geometry; colors only from [NeonPalette].

## How far the scenery reaches beyond the border (m).
const FAR := 9000.0
## Distances of the mountain rings beyond the border and their height share.
const RING_STEPS: Array[float] = [0.0, 250.0, 700.0, 1500.0, 2800.0, 5000.0, FAR]
const RING_SHARE: Array[float] = [1.0, 1.4, 2.6, 3.4, 2.2, 0.8, 0.0]
## Base height of the mountain ring (m); the noise varies it.
const PEAK := 120.0
## Points along the border per side (mountains, plain).
const SIDE_STEPS := 48
const EXIT_LENGTH := 1800.0
const EXIT_WIDTH := 9.0
## Distance (m) from a street exit in which the mountains open a pass.
const PASS := 60.0


## Four quads around [param area] out to [constant FAR] at height [param y] (sea, plain).
static func ring_plane(area: Rect2, y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var o := area.grow(FAR)
	var bands: Array[Rect2] = [
		Rect2(o.position, Vector2(o.size.x, area.position.y - o.position.y)),
		Rect2(Vector2(o.position.x, area.end.y), Vector2(o.size.x, o.end.y - area.end.y)),
		Rect2(
			Vector2(o.position.x, area.position.y),
			Vector2(area.position.x - o.position.x, area.size.y)
		),
		Rect2(Vector2(area.end.x, area.position.y), Vector2(o.end.x - area.end.x, area.size.y)),
	]
	st.set_normal(Vector3.UP)
	for r: Rect2 in bands:
		var a := Vector3(r.position.x, y, r.position.y)
		var b := Vector3(r.end.x, y, r.position.y)
		var c := Vector3(r.end.x, y, r.end.y)
		var d := Vector3(r.position.x, y, r.end.y)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	return st.commit()


## Mountain ring around [param area]: [param base] is the border height at a border point,
## [param exits] the street exits ({pos, dir}) that keep a pass open.
static func mountains(
	area: Rect2, base: Callable, exits: Array[Dictionary], seed: int
) -> ArrayMesh:
	var border := border_points(area)
	var grid: Array[PackedVector3Array] = []
	for k: int in RING_STEPS.size():
		var row := PackedVector3Array()
		for p: Vector2 in border:
			var out := _outward(area, p)
			var at := p + out * RING_STEPS[k]
			var h := float(base.call(p)) if k == 0 else _peak(at, k, seed)
			h = _open_pass(at, h, float(base.call(p)), exits)
			row.append(Vector3(at.x, h, at.y))
		grid.append(row)
	return _strip_mesh(grid)


## Points along the border of [param area] (clockwise, closed).
static func border_points(area: Rect2) -> Array[Vector2]:
	var corners: Array[Vector2] = [
		area.position,
		Vector2(area.end.x, area.position.y),
		area.end,
		Vector2(area.position.x, area.end.y),
	]
	var out: Array[Vector2] = []
	for side: int in 4:
		var a := corners[side]
		var b := corners[(side + 1) % 4]
		for i: int in SIDE_STEPS:
			out.append(a.lerp(b, float(i) / SIDE_STEPS))
	out.append(corners[0])
	return out


## Vertical haze band at [param distance] beyond the border: opaque at the ground, clear
## at [param height] (vertex colors carry the alpha).
static func haze_wall(area: Rect2, distance: float, height: float, y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := border_points(area.grow(distance))
	var low := Color(NeonPalette.FOG, 0.85)
	var high := Color(NeonPalette.FOG, 0.0)
	for i: int in ring.size() - 1:
		var a := ring[i]
		var b := ring[i + 1]
		var quad := [
			[Vector3(a.x, y, a.y), low],
			[Vector3(b.x, y, b.y), low],
			[Vector3(b.x, y + height, b.y), high],
			[Vector3(a.x, y + height, a.y), high],
		]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(quad[j][1])
			st.add_vertex(quad[j][0])
	return st.commit()


## Road strips from every exit straight out to the horizon at the border height [param base].
static func exit_roads(exits: Array[Dictionary], base: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for e: Dictionary in exits:
		var p: Vector2 = e["pos"]
		var d: Vector2 = e["dir"]
		var side := Vector2(-d.y, d.x) * EXIT_WIDTH * 0.5
		var y := float(base.call(p)) + 0.08
		var far := p + d * EXIT_LENGTH
		var q := [p - side, p + side, far + side, far - side]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(Vector3(q[j].x, y, q[j].y))
	return st.commit()


## Unit direction out of [param area] at border point [param p].
static func _outward(area: Rect2, p: Vector2) -> Vector2:
	return (p - area.get_center()).normalized()


static func _peak(at: Vector2, ring: int, seed: int) -> float:
	var n := sin(at.x * 0.0021 + float(seed % 97)) * cos(at.y * 0.0017 - float(seed % 53))
	var m := sin((at.x + at.y) * 0.0063 + float(seed % 31))
	return PEAK * RING_SHARE[ring] * (0.75 + 0.35 * n + 0.15 * m)


## Lowers the mountains along the street exits to the road height (a pass).
static func _open_pass(at: Vector2, h: float, road: float, exits: Array[Dictionary]) -> float:
	for e: Dictionary in exits:
		var p: Vector2 = e["pos"]
		var d: Vector2 = e["dir"]
		var t := (at - p).dot(d)
		if t < -PASS:
			continue
		var off := absf((at - p).dot(Vector2(-d.y, d.x)))
		var open := clampf((off - PASS * 0.5) / PASS, 0.0, 1.0)
		h = minf(h, lerpf(road - 1.0, h, open))
	return h


static func _strip_mesh(grid: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in grid.size() - 1:
		var a := grid[k]
		var b := grid[k + 1]
		for i: int in a.size() - 1:
			for v: Vector3 in [a[i], b[i], b[i + 1], a[i], b[i + 1], a[i + 1]]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()
