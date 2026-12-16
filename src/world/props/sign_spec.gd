class_name SignSpec
extends RefCounted
## Spec of a neon sign (data only).
##
## The spec describes a sign on a street facade or on the roof:
## center, facing of the lettering, size along the sign axes and color.
## The SignFactory builds the geometry from this spec; the spec itself is
## pure and thus freely testable.

enum Kind { VERTICAL, SHOP, BILLBOARD }

## Type of the sign (vertical lettering, shop sign, billboard).
var kind: Kind = Kind.VERTICAL
## Text of the sign.
var text: String = ""
## Center of the sign body in world coordinates.
var center: Vector3 = Vector3.ZERO
## Facing of the lettering, horizontal (unit vector).
var normal: Vector3 = Vector3.FORWARD
## Size of the sign body: x = width along the facade, y = height,
## z = depth along [member normal].
var size: Vector3 = Vector3.ZERO
## Length of the facade (for the shops' light strip).
var facade_width: float = 0.0
## Color of the neon.
var color: Color = Color.BLACK
## Does the sign flicker (phase signal of the factory).
var flicker: bool = false
## Phase offset of the flicker sequence.
var flicker_phase: float = 0.0
## Point on the masonry behind the sign and the facade's outward normal;
## zero normal = no facade behind it (no color wash).
var wall: Vector3 = Vector3.ZERO
var wall_normal: Vector3 = Vector3.ZERO


## Puts the sign [out] meters in front of the masonry point [wall] along [normal].
func place(wall_point: Vector3, normal: Vector3, out: float) -> void:
	wall = wall_point
	wall_normal = normal
	center = wall_point + normal * out
