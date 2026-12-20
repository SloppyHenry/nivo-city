class_name CarBoxHit
extends RefCounted
## Car-to-car collision with rotated rectangles that match the voxel body
## ([VehicleParts]: 1.8 m wide, 4.0 m long, pivot in the center). Separating axis test
## in the xz plane: two cars side by side in neighbouring lanes do not touch.
## Poses are [code]Vector3(x, z, yaw)[/code] with the yaw convention of [CarPhysics].

## Half width and half length of a car body (m) plus a small safety margin.
const HALF := Vector2(0.9 + 0.05, 2.0 + 0.05)


## Corner-free description of a box: center and its two unit axes (side, forward).
static func _axes(yaw: float) -> Array[Vector2]:
	var fwd := Vector2(sin(yaw), cos(yaw))
	return [Vector2(fwd.y, -fwd.x), fwd]


## Projected half size of a box with [param axes] onto axis [param n].
static func _radius(axes: Array[Vector2], n: Vector2) -> float:
	return HALF.x * absf(axes[0].dot(n)) + HALF.y * absf(axes[1].dot(n))


## Push vector that moves box [param a] out of box [param b]; ZERO if they don't overlap.
static func push(a: Vector3, b: Vector3) -> Vector2:
	var ca := Vector2(a.x, a.y)
	var cb := Vector2(b.x, b.y)
	var d := ca - cb
	if d.length() > (HALF.length() * 2.0):
		return Vector2.ZERO
	var aa := _axes(a.z)
	var ab := _axes(b.z)
	var best := INF
	var best_n := Vector2.ZERO
	for n: Vector2 in [aa[0], aa[1], ab[0], ab[1]]:
		var overlap := _radius(aa, n) + _radius(ab, n) - absf(d.dot(n))
		if overlap <= 0.0:
			return Vector2.ZERO
		if overlap < best:
			best = overlap
			best_n = n if d.dot(n) >= 0.0 else -n
	return best_n * best


## Push that moves a circle at [param p] with [param radius] out of box [param box].
static func push_circle(p: Vector2, radius: float, box: Vector3) -> Vector2:
	var ax := _axes(box.z)
	var d := p - Vector2(box.x, box.y)
	var local := Vector2(d.dot(ax[0]), d.dot(ax[1]))
	var near := local.clamp(-HALF, HALF)
	var off := local - near
	if off.length_squared() >= radius * radius:
		return Vector2.ZERO
	if off == Vector2.ZERO:
		var room := HALF - local.abs()
		off = Vector2(signf(local.x) * (room.x + radius), 0.0)
		if room.y < room.x:
			off = Vector2(0.0, signf(local.y) * (room.y + radius))
		return ax[0] * off.x + ax[1] * off.y
	var out := off.normalized() * (radius - off.length())
	return ax[0] * out.x + ax[1] * out.y


## True if the two car bodies overlap.
static func overlaps(a: Vector3, b: Vector3) -> bool:
	return push(a, b) != Vector2.ZERO


## Distance (m) from point [param p] to the closest edge of box [param box] (0 inside).
static func distance_to(p: Vector2, box: Vector3) -> float:
	var ax := _axes(box.z)
	var d := p - Vector2(box.x, box.y)
	var local := Vector2(d.dot(ax[0]), d.dot(ax[1]))
	return (local - local.clamp(-HALF, HALF)).length()
