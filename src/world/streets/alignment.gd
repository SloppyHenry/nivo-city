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
