class_name InteriorWalk
extends RefCounted
## Horizontal part of [InteriorBody]: the hip sphere moves until something stops it, glides
## on along that surface and steps up onto stairs. The sphere never ends up touching
## anything: a sphere that already touches a mesh is no longer stopped by it. Only chains
## physics queries of the engine, so it lives here and not in the native library.

## Air kept between the sphere and what it glides along (m).
const SKIN := 0.002
## The surface that stopped the sphere is looked for this far ahead (m).
const TOUCH := 0.01
## Surfaces one move can glide along (wall, corner, door edge).
const GLIDES := 4
## Where the full sphere doesn't fit (doors closing on the figure, furniture put on top of
## it), a smaller one gets it out; walls still hold it.
const TIGHT: Array[float] = [0.297, 0.29, 0.25, 0.2, 0.1, 0.03]
## With less room than this radius the figure is stuck in something: it is pushed out, at most
## [const PUSH] per move (m), and climbs nothing.
const SNUG := 0.295
const PUSH := 0.02
## No step leads from more room to less than this (radius, m): bars let smaller spheres pass.
const ROOM := 0.26
## Edges up to this much above [const InteriorBody.STEP] still count as a step (m).
const STEP_EPS := 0.03
## A step needs a floor this far behind its edge; rails and low walls have none (m).
const TREAD := 0.2
## Outer edge of the tread, looked at this far behind the edge (m).
const NOSE := 0.03
## Contacts flatter than this (normal.y) are walls beside the figure, not steps below it.
const HANG := 0.1
## On its way up a step the figure moves aside at most this far (m) for a handrail or the like,
## and only if that is beside it (normal.y), not above its head.
const DODGE := 0.06
const BESIDE := 0.8
## Going up onto a step must get the figure at least this share of the way ahead.
const MIN_SHARE := 0.25

static var _spheres: Dictionary = {}


## Moves the feet from [param from] by the horizontal [param way]. Edges up to
## [const InteriorBody.STEP] above [param base] (floor below the figure) are climbed.
static func glide(
	space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3, base: float
) -> Vector3:
	var radius := fit(space, from)
	var tight := radius < SNUG
	var at := from
	if tight:
		at = _push_out(space, from, radius)
		radius = fit(space, at)
	else:
		at = _off_wall(space, from, radius)
	var left := way
	var walls: Array[Vector3] = []
	for i: int in GLIDES:
		if left.length() < 0.0001:
			break
		# Looks a little further than it goes: what is reached exactly stops nothing any more.
		var length := left.length()
		var dir := left / length
		var share := clear_share(space, at, dir * (length + 2.0 * SKIN), radius)
		var go := clampf(share * (length + 2.0 * SKIN) - SKIN, 0.0, length)
		at += dir * go
		if go >= length:
			break
		left = dir * (length - go)
		var hit := _touched(space, at, left, radius)
		if hit.is_empty():
			break
		var up := at if tight else _step_up(space, at, left, hit, base, radius)
		if up != at:
			return up
		var normal := _flat(hit["normal"])
		if normal == Vector3.ZERO:
			break
		var gap := normal * clampf(SKIN - _gap(at, hit, radius), 0.0, SKIN)
		at += gap * clear_share(space, at, gap, radius)
		walls.append(normal)
		left = _along(left, walls)
		if left.dot(way) <= 0.0:
			break
	return at


## Share of [param motion] the sphere can go from [param feet].
static func clear_share(
	space: PhysicsDirectSpaceState3D, feet: Vector3, motion: Vector3, radius: float
) -> float:
	var q := _query(feet, radius)
	q.motion = motion
	var r := space.cast_motion(q)
	return r[0] if not r.is_empty() else 1.0


## Largest radius that touches nothing at [param feet].
static func fit(space: PhysicsDirectSpaceState3D, feet: Vector3) -> float:
	if space.intersect_shape(_query(feet, InteriorBody.RADIUS), 1).is_empty():
		return InteriorBody.RADIUS
	for r: float in TIGHT:
		if space.intersect_shape(_query(feet, r), 1).is_empty():
			return r
	return TIGHT[-1]


## [param at], moved a hair aside if on its way down by [param fall] the sphere hangs on the
## upper edge of a wall right beside it. Edges of steps are met further below the middle.
static func beside_edge(
	space: PhysicsDirectSpaceState3D, at: Vector3, fall: Vector3, radius: float
) -> Vector3:
	var hit := space.get_rest_info(_query(at + fall + Vector3.DOWN * SKIN, radius + SKIN))
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > HANG:
		return at
	var aside := _flat(hit["normal"]) * SKIN * 2.0
	return at + aside * clear_share(space, at, aside, radius)


## [param at], moved aside if on its way up by [param rise] the sphere catches on something that
## sticks out beside it, such as the end of a handrail; unchanged if there is no room.
static func under_rail(
	space: PhysicsDirectSpaceState3D, at: Vector3, rise: Vector3, radius: float
) -> Vector3:
	var hit := space.get_rest_info(_query(at + rise, radius + SKIN))
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > BESIDE:
		return at
	var off := at + rise + Vector3.UP * InteriorBody.HIP - (hit["point"] as Vector3)
	var ways: Array[Vector3] = [_flat(off)]
	# Straight away from it may lead on under it: also away from the wall it is fixed to.
	var wall := space.get_rest_info(_query(at, radius + 2.0 * SKIN))
	if not wall.is_empty():
		ways.append(_flat(wall["normal"]))
	var reach := radius + 2.0 * SKIN
	# Enough for where the way up ends, else for the widest part of the sphere passing by.
	for wide: float in [sqrt(maxf(reach * reach - off.y * off.y, 0.0)), reach]:
		for out: Vector3 in ways:
			var along := off.dot(out)
			var across := Vector2(off.x, off.z).length_squared() - along * along
			var aside := out * (sqrt(maxf(wide * wide - across, 0.0)) - along)
			if aside.length() > DODGE or clear_share(space, at, aside, radius) < 1.0:
				continue
			if clear_share(space, at + aside, rise, radius) >= 1.0:
				return at + aside
	return at


## Distance between the sphere at [param at] and the surface of [param hit].
static func _gap(at: Vector3, hit: Dictionary, radius: float) -> float:
	var middle := at + Vector3.UP * InteriorBody.HIP
	return (middle - (hit["point"] as Vector3)).dot(hit["normal"]) - radius


## [param way] without the part that leads into what the sphere at [param at] touches.
static func beside(space: PhysicsDirectSpaceState3D, at: Vector3, way: Vector3) -> Vector3:
	var hit := space.get_rest_info(_query(at, InteriorBody.RADIUS + SKIN))
	return way if hit.is_empty() else _along(way, [_flat(hit["normal"])])


## [param at], or a little out of what it is stuck in, so that the next step finds its way.
static func freed(space: PhysicsDirectSpaceState3D, at: Vector3) -> Vector3:
	var radius := fit(space, at)
	return at if radius >= SNUG else _push_out(space, at, radius)


## Going up or down can end closer to a wall than [const SKIN]; it would stop nothing any more.
static func _off_wall(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float) -> Vector3:
	var hit := space.get_rest_info(_query(at, radius + SKIN * 0.5))
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > HANG:
		return at
	var way := _flat(hit["normal"]) * (SKIN - _gap(at, hit, radius))
	return at + way * clear_share(space, at, way, radius)


## A little way out of what overlaps the full sphere, if that makes more room.
static func _push_out(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float) -> Vector3:
	var hit := space.get_rest_info(_query(at, InteriorBody.RADIUS))
	if hit.is_empty():
		return at
	var depth := -_gap(at, hit, InteriorBody.RADIUS)
	var way := _flat(hit["normal"]) * clampf(depth + SKIN, 0.0, PUSH)
	var out := at + way * clear_share(space, at, way, radius)
	return out if fit(space, out) >= radius else at


## [param left] without the parts that lead into one of [param walls].
static func _along(left: Vector3, walls: Array[Vector3]) -> Vector3:
	var out := left
	for n: Vector3 in walls:
		out -= n * minf(out.dot(n), 0.0)
	for n: Vector3 in walls:
		if out.dot(n) < -0.0001:
			return Vector3.ZERO  # corner: no way along both
	return out


## Lifts the sphere over the edge it ran into if that is a step; else returns [param at].
static func _step_up(
	space: PhysicsDirectSpaceState3D,
	at: Vector3,
	left: Vector3,
	hit: Dictionary,
	base: float,
	radius: float
) -> Vector3:
	var edge: Vector3 = hit["point"]
	var inward := -_flat(hit["normal"])
	if inward.dot(left) <= 0.0:  # touched from above
		inward = left.normalized()
	if edge.y > base + InteriorBody.STEP + STEP_EPS:
		return at
	if not _climbable(hit) or not _has_tread(space, edge, inward):
		return at
	# Counted from the floor: feet on the edge of something don't get up twice. Where something
	# above leaves no room for the full height, just as high as the step is.
	for height: float in [base + InteriorBody.STEP - at.y, edge.y - at.y]:
		var up := _over(space, at, left, height, radius)
		if up != at:
			return up
	return at


## [param at], raised by [param height] and moved along [param left]; unchanged if it gets
## nowhere up there.
static func _over(
	space: PhysicsDirectSpaceState3D, at: Vector3, left: Vector3, height: float, radius: float
) -> Vector3:
	var lift := Vector3.UP * maxf(height, 0.0)
	var start := at
	var share := clear_share(space, at, lift, radius)
	if share < 1.0:  # below the edge of a ceiling that sticks out beside the stairs
		start = under_rail(space, at, lift, radius)
		if start != at:
			share = 1.0
			left = _along(left, [_flat(start - at)])
	var raised := start + lift * share - Vector3.UP * SKIN
	if raised.y <= at.y:
		return at
	var least := left.length() * MIN_SHARE
	share = clear_share(space, raised, left, radius)
	if share < 1.0:  # leaning against the wall beside the stairs: on along it
		var wall := _touched(space, raised, left, radius)
		var on := Vector3.ZERO if wall.is_empty() else _along(left, [_flat(wall["normal"])])
		var far := clear_share(space, raised, on, radius)
		if on.length() * far > left.length() * share:
			left = on
			share = far
	var go := left.length() * share - (SKIN if share < 1.0 else 0.0)
	return raised + left.normalized() * go if go > least else at


## Stairs are part of the building mesh; furniture, doors and cabins are boxes.
static func _climbable(hit: Dictionary) -> bool:
	var shape := PhysicsServer3D.body_get_shape(hit["rid"], hit["shape"])
	return PhysicsServer3D.shape_get_type(shape) == PhysicsServer3D.SHAPE_CONCAVE_POLYGON


## Is there a floor to stand on at [param edge], and does it (or the next step) go on?
static func _has_tread(space: PhysicsDirectSpaceState3D, edge: Vector3, inward: Vector3) -> bool:
	for depth: float in [NOSE, TREAD]:
		var p := edge + inward * depth
		var top := p + Vector3.UP * (0.05 if depth == NOSE else InteriorBody.STEP + STEP_EPS)
		var ray := PhysicsRayQueryParameters3D.create(top, p + Vector3.DOWN * 0.05)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) < InteriorBody.MAX_SLOPE_Y:
			return false
	return true


## What stops the sphere at [param at] on its way along [param left]; {} if unknown.
static func _touched(
	space: PhysicsDirectSpaceState3D, at: Vector3, left: Vector3, radius: float
) -> Dictionary:
	var hit := space.get_rest_info(_query(at + left.normalized() * TOUCH, radius))
	if hit.is_empty():  # almost parallel to the wall
		hit = space.get_rest_info(_query(at, radius + SKIN))
	return hit


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


static func _query(feet: Vector3, radius: float) -> PhysicsShapeQueryParameters3D:
	if not _spheres.has(radius):
		var ball := SphereShape3D.new()
		ball.radius = radius
		_spheres[radius] = ball
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _spheres[radius]
	q.transform = Transform3D(Basis(), feet + Vector3.UP * InteriorBody.HIP)
	return q
