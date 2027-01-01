class_name WaveGrid
extends RefCounted
## Geometry of the wave field ([WaveField]): a square of [member size] texels over
## [member meters] m that follows a focus point in whole texels, so the waves never slide
## against the world. Also the edge mask (dry ground, walls, other water levels) and the
## packing of the drops for the step shader. Pure arithmetic, no GPU.

## Texels per edge of the mask; the mask reaches [constant MASK_PAD] beyond the field.
const MASK_PAD := 1.25
## Water within this many m of the field level counts as the same water.
const SAME_LEVEL := 0.25
## Shallower than this (m) is shore: waves run back from it.
const SHORE := 0.03
## Most drops per step (array size in the step shader).
const MAX_DROPS := 24
## Radius (m) around the focus whose water decides the field's level.
const LEVEL_REACH := 8.0

var size := 256
var meters := 40.0
## World position (x, z) of texel (0, 0)'s corner.
var origin := Vector2.ZERO
## Texels the origin moved at the last [method follow]; the step shader reads shifted by it.
var shift := Vector2i.ZERO
var mask_size := 64
var mask_origin := Vector2.ZERO
## Water level the field belongs to; NaN = no water near.
var level := NAN
## Water and dry ground both lie in the mask: the wind's waves break at an edge.
var edged := false


func _init(texels := 256, span := 40.0, mask_texels := 64) -> void:
	size = texels
	meters = span
	mask_size = mask_texels


func texel() -> float:
	return meters / float(size)


## The world point (x, z) in the middle of the field: its last focus.
func middle() -> Vector2:
	return origin + Vector2.ONE * meters * 0.5


## Moves the field so that [param focus] lies in its middle, snapped to whole texels.
## Returns true if it moved.
func follow(focus: Vector2) -> bool:
	var t := texel()
	var want := ((focus - Vector2.ONE * meters * 0.5) / t).round() * t
	var moved := Vector2i(((want - origin) / t).round())
	shift = moved
	if moved == Vector2i.ZERO:
		return false
	origin += Vector2(moved) * t
	return true


## Puts the field at [param focus] without a shift (start, teleport).
func place(focus: Vector2) -> void:
	follow(focus)
	shift = Vector2i.ZERO


## Field uv (0..1) of a world point.
func uv_of(p: Vector2) -> Vector2:
	return (p - origin) / meters


func contains(p: Vector2, margin := 0.0) -> bool:
	var uv := uv_of(p)
	var m := margin / meters
	return uv.x >= m and uv.y >= m and uv.x <= 1.0 - m and uv.y <= 1.0 - m


func mask_span() -> float:
	return meters * MASK_PAD


func mask_cell() -> float:
	return mask_span() / float(mask_size)


## true if the mask must be built anew because the field left its middle part.
func mask_stale(focus: Vector2) -> bool:
	var mid := mask_origin + Vector2.ONE * mask_span() * 0.5
	return absf(focus.x - mid.x) > meters * 0.1 or absf(focus.y - mid.y) > meters * 0.1


## Points (cell centres) the mask asks the water query for, around [param focus].
func mask_points(focus: Vector2) -> PackedVector2Array:
	var c := mask_cell()
	mask_origin = ((focus - Vector2.ONE * mask_span() * 0.5) / c).floor() * c
	var out := PackedVector2Array()
	out.resize(mask_size * mask_size)
	for z: int in mask_size:
		for x: int in mask_size:
			out[z * mask_size + x] = mask_origin + (Vector2(x, z) + Vector2.ONE * 0.5) * c
	return out


## Mask bytes (255 = water of the field's level, 0 = edge) from packed water samples
## ([WaterQuery.at_many], [param stride] floats each). Sets [member level] from the sample
## nearest to [param focus]; NaN without water.
## A known [param at_level] (water right at the player) wins over the samples.
func build_mask(
	samples: PackedFloat32Array, stride: int, focus: Vector2, at_level := NAN
) -> PackedByteArray:
	var n := mask_size * mask_size
	var out := PackedByteArray()
	out.resize(n)
	level = at_level if not is_nan(at_level) else _level_near(samples, stride, focus)
	edged = false
	if is_nan(level) or samples.size() < n * stride:
		return out
	for i: int in n:
		var lv := samples[i * stride]
		var deep := samples[i * stride + 2]
		if not is_nan(lv) and absf(lv - level) <= SAME_LEVEL and deep > SHORE:
			out[i] = 255
		else:
			edged = true
	return out


## Level of the water around [param focus]: the median of the wet samples within
## [constant LEVEL_REACH] m, else the nearest wet sample (NaN if none is wet).
func _level_near(samples: PackedFloat32Array, stride: int, focus: Vector2) -> float:
	var c := mask_cell()
	var best := INF
	var lv := NAN
	var near := PackedFloat32Array()
	for i: int in mini(mask_size * mask_size, samples.size() / maxi(stride, 1)):
		var l := samples[i * stride]
		if is_nan(l) or samples[i * stride + 2] <= SHORE:
			continue
		var p := mask_origin + (Vector2(i % mask_size, i / mask_size) + Vector2.ONE * 0.5) * c
		var d := p.distance_squared_to(focus)
		if d < LEVEL_REACH * LEVEL_REACH:
			near.append(l)
		if d < best:
			best = d
			lv = l
	if near.is_empty():
		return lv
	near.sort()
	return near[near.size() / 2]


## Mask uv rectangle relative to the field: (offset, scale) so that mask_uv = uv * z + xy.
func mask_rect() -> Vector4:
	var s := meters / mask_span()
	var o := (origin - mask_origin) / mask_span()
	return Vector4(o.x, o.y, s, s)


## Packs [param drops] (x, z world, radius m, strength) for the shader: field uv, radius in
## uv (negative for a burst), strength; drops outside the field are left out, at most [constant MAX_DROPS].
func pack(drops: Array[Vector4]) -> PackedVector4Array:
	var out := PackedVector4Array()
	for d: Vector4 in drops:
		if out.size() >= MAX_DROPS:
			break
		var p := Vector2(d.x, d.y)
		if not contains(p, absf(d.z)):
			continue
		var uv := uv_of(p)
		out.append(Vector4(uv.x, uv.y, d.z / meters, d.w))
	return out


## Hull slots ([method WaveHull.slot] pairs, world) in field uv, padded to [constant WaveHull.MOST].
func pack_hulls(slots: Array[Vector4]) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(WaveHull.MOST * 2)
	for i: int in mini(slots.size(), out.size()) / 2:
		var c := slots[i * 2]
		var uv := uv_of(Vector2(c.x, c.y))
		out[i * 2] = Vector4(uv.x, uv.y, c.z / meters, c.w / meters)
		out[i * 2 + 1] = slots[i * 2 + 1]
	return out
