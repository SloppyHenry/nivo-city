class_name FallsMesh
extends RefCounted
## Waterfalls and rapids of the rivers ([method WorksBuild.falls]) and the overflow of a dam:
## a falling water sheet from the upper to the lower level across the river and a few spray
## veils at its foot. UV.y runs downwards (0 at the lip), COLOR.r = share of a full fall.

## Spray veils per fall and their height above the lower water in m.
const VEILS := 3
const VEIL_H := 2.2


## Sheets and spray of all falls of river [param r] for step height [param step]:
## [sheet arrays, spray arrays] (empty arrays if none).
static func river(r: PackedFloat32Array, step: float) -> Array:
	var sheet := SurfaceTool.new()
	var spray := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	spray.begin(Mesh.PRIMITIVE_TRIANGLES)
	var found := WorksBuild.falls(r, step)
	var s := WaterSet.STRIDE
	for k: int in range(0, found.size(), 4):
		var i := int(found[k])
		var j := int(found[k + 1])
		var share := clampf(found[k + 2] / maxf(step, 0.1), 0.2, 1.0)
		var a := Vector2(r[i * s], r[i * s + 1])
		var b := Vector2(r[j * s], r[j * s + 1])
		var half := r[i * s + 2] * 0.55
		add(sheet, spray, a, b, half, Vector2(r[i * s + 4], r[j * s + 4]), share)
	return [_commit(sheet), _commit(spray)]


## One fall from lip [param a] to foot [param b] with half width [param half] and levels
## (upper, lower) [param lv]; [param share] 0…1 sets how white it gets.
static func add(
	sheet: SurfaceTool,
	spray: SurfaceTool,
	a: Vector2,
	b: Vector2,
	half: float,
	lv: Vector2,
	share: float
) -> void:
	var d := (b - a).normalized()
	var side := Vector2(-d.y, d.x) * half
	var top := lv.x - TerrainMesh.SINK + 0.05
	var low := lv.y - TerrainMesh.SINK + 0.05
	var lip := a + d * 0.5
	var col := Color(share, 1.0, 0.0)
	WaveSources.falls.append(Vector4(b.x, b.y, half, lv.y))
	_quad(
		sheet, [_v(lip - side, top), _v(lip + side, top), _v(b + side, low), _v(b - side, low)], col
	)
	for v: int in VEILS:
		var c := b - d * (0.5 + v * 0.9) + side * ((v - 1) * 0.5)
		var w := side.normalized() * half * 0.6
		var y := low + VEIL_H * share
		_quad(spray, [_v(c - w, y), _v(c + w, y), _v(c + w, low), _v(c - w, low)], col)


static func _quad(st: SurfaceTool, v: Array, c: Color) -> void:
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(c)
		st.set_uv(uv[i])
		st.add_vertex(v[i])


static func _commit(st: SurfaceTool) -> Array:
	var m := st.commit()
	return [] if m.get_surface_count() == 0 else m.surface_get_arrays(0)


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)
