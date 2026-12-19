class_name Alignment
extends RefCounted
## Horizontal alignment of streets and rails: straights, circular arcs and transition curves
## that join tangentially (Rust `AlignmentNative`, `native/rust/src/alignment`). Elements
## are 4 floats each: heading jump at the start, length, curvature at start and end
## (1/m, positive = left turn, heading 0 = +x toward +z).

const NATIVE := &"AlignmentNative"


static func active() -> bool:
	return ClassDB.class_exists(NATIVE)


## Fits [param line] (xz) within [param tol] m: [start heading, elements…].
static func fit(line: PackedVector2Array, tol: float) -> PackedFloat64Array:
	return ClassDB.class_call_static(NATIVE, &"fit", line, tol)


## Points from [param at] with heading [param h] along [param els], at most [param step] m
## apart; element joints are always included.
static func sample(
	at: Vector2, h: float, els: PackedFloat64Array, step: float
) -> PackedVector2Array:
	return ClassDB.class_call_static(NATIVE, &"sample", at.x, at.y, h, els, step)


## End of the alignment: [x, z, heading].
static func end_pose(at: Vector2, h: float, els: PackedFloat64Array) -> PackedFloat64Array:
	return ClassDB.class_call_static(NATIVE, &"end_pose", at.x, at.y, h, els)


## Arc from [param at] with heading [param h] that keeps it and ends at [param to]:
## elements, empty if it would fold back.
static func tangent_arc(at: Vector2, h: float, to: Vector2) -> PackedFloat64Array:
	return ClassDB.class_call_static(NATIVE, &"tangent_arc", at.x, at.y, h, to.x, to.y)


## Corner at [param pi] between the straights from [param a] and to [param b], rounded with
## the largest arc with transition curves that fits (radius at most [param r_max], 0 = no
## limit): [start heading, radius, elements…]; empty if impossible.
static func fillet(a: Vector2, pi: Vector2, b: Vector2, r_max: float) -> PackedFloat64Array:
	return ClassDB.class_call_static(NATIVE, &"fillet", a, pi, b, r_max)


## Smallest radius of [param els] (INF for straights only).
static func min_radius(els: PackedFloat64Array) -> float:
	var k := 0.0
	for i: int in range(0, els.size() - 3, 4):
		k = maxf(k, maxf(absf(els[i + 2]), absf(els[i + 3])))
	return 1.0 / k if k > 1e-9 else INF
