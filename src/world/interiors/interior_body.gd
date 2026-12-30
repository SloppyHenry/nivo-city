class_name InteriorBody
extends RefCounted
## Player movement indoors. Outdoors the
## [AvatarController] pushes the figure out of lot rectangles; indoors the
## floor collision of the [InteriorRoom] applies: a sphere at hip height glides along
## walls and over steps ([InteriorWalk]), a ray downward finds the floor (ramp, floor).

const RADIUS := 0.3
## Sphere center above the feet. Its lower side is just above 0.25 m, the height of a stair
## riser in the building models: thresholds, ramps and single steps don't touch it.
const HIP := 0.57
## The ray searches for the floor from this far above the feet (step height).
## Stair risers in the building models are up to 0.5 m.
const STEP := 0.5
## Longest distance moved in one go (m).
const PART := 0.12
const DROP := 2.0
## Without a floor within [const DROP], the figure falls up to this far.
const FALL := 60.0
## Deepest the feet can be stuck in a floor and still get lifted out.
const SINK := 1.0
## Free height needed above a floor the figure steps up onto.
const HEADROOM := 1.2
## Steeper surfaces (normal.y below this, about 50°) can't be walked up.
const MAX_SLOPE_Y := 0.64
## Width of the bevel along the edge of a step (m).
const BEVEL := 0.08
## Camera distance in front of a wall.
const CAMERA_GAP := 0.2


## New position for a step from [from] to [to] (y from the floor). Long steps (running at a
## low frame rate) go in parts, so stairs are climbed the same way.
static func move(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Vector3:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var parts := maxi(ceili(way.length() / PART), 1)
	var at := from
	for i: int in parts:
		at = _part(space, at, way / parts)
	return at


static func _part(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3) -> Vector3:
	var under := _floor_hit(space, from, from.y)
	var gap := INF if under.is_empty() else from.y - (under["position"] as Vector3).y
	# Feet already stuck inside a floor slab (teleport to an estimated height): lift
	# out. Checked at the old position only: after a step the new point may sit in a
	# stair flight or wall edge, and lifting there would climb it.
	# Where the hip sphere is free the feet are in no slab: many floors have no underside, and
	# a figure right below one would be lifted through it.
	if absf(gap) >= 0.05 and InteriorWalk.fit(space, from) < InteriorWalk.SNUG:
		var sunk: Variant = _sunk_floor(space, from)
		if sunk != null:
			return Vector3(from.x, sunk, from.z)
	# On the edge of a step the feet are above the floor; steps count from the floor.
	var base := from.y - gap if gap > 0.0 and gap <= STEP else from.y
	# What the sphere already touches stops it no longer: it would sink into a wall or a railing,
	# and the small one that gets it out again fits between the bars. Then only along it.
	for along: bool in [false, true]:
		var go := InteriorWalk.beside(space, from, way) if along else way
		var at := from
		if go.length() > 0.0001:
			at = InteriorWalk.glide(space, from, go, base)
		var out := _settle(space, from, at, base)
		var room := InteriorWalk.fit(space, out)
		if room >= InteriorWalk.ROOM or room >= InteriorWalk.fit(space, from):
			return out
	return InteriorWalk.freed(space, from)


## Puts the feet at [param at] on the floor, or back to [param from] where nobody can stand.
static func _settle(
	space: PhysicsDirectSpaceState3D, from: Vector3, at: Vector3, base: float
) -> Vector3:
	var ref_y := base + InteriorWalk.STEP_EPS
	var hit := _floor_hit(space, at, ref_y)
	if hit.is_empty():  # over a stairwell or gap: fall instead of floating
		hit = _floor_hit(space, at, ref_y, FALL)
	if hit.is_empty():
		return Vector3(at.x, from.y, at.z)
	var y := (hit["position"] as Vector3).y
	if y > base + 0.05 and (hit["normal"] as Vector3).abs().y < MAX_SLOPE_Y:
		y = _above_bevel(space, at, hit["normal"], ref_y)
		if y == INF:
			return from  # wall or steep roof: no climbing
	var fall := Vector3.UP * (y - at.y)
	if absf(fall.y) < 0.001:
		return Vector3(at.x, y, at.z)
	# The sphere rolls over the edges of steps, up and down, and never sinks into one.
	var radius := InteriorWalk.fit(space, at)
	var share := InteriorWalk.clear_share(space, at, fall, radius)
	if share < 1.0 and fall.y < 0.0:
		at = InteriorWalk.beside_edge(space, at, fall * share, radius)
		share = InteriorWalk.clear_share(space, at, fall, radius)
	elif share < 1.0:
		var aside := InteriorWalk.under_rail(space, at, fall, radius)
		var floor_y: Variant = floor_at(space, aside, ref_y) if aside != at else null
		if floor_y != null and absf(float(floor_y) - y) < 0.01:
			at = aside
			share = 1.0
	if share >= 1.0:
		return Vector3(at.x, y, at.z)
	if fall.y > 0.0:
		return from  # no room for the figure up there
	return at + fall * share + Vector3.UP * InteriorWalk.SKIN


## The steps of the building models have a narrow steep bevel along their edge: height of the
## tread right behind it. INF if the slope goes on (roof) or leads higher than a step.
static func _above_bevel(
	space: PhysicsDirectSpaceState3D, at: Vector3, normal: Vector3, ref_y: float
) -> float:
	var inward := -Vector3(normal.x, 0.0, normal.z).normalized() * signf(normal.y)
	var hit := _floor_hit(space, at + inward * BEVEL, ref_y)
	if hit.is_empty() or (hit["normal"] as Vector3).abs().y < MAX_SLOPE_Y:
		return INF
	return (hit["position"] as Vector3).y


## Floor height below [p], searched from [ref_y] + [const STEP]; null without floor.
static func floor_at(space: PhysicsDirectSpaceState3D, p: Vector3, ref_y: float) -> Variant:
	var hit := _floor_hit(space, p, ref_y)
	return null if hit.is_empty() else (hit["position"] as Vector3).y


static func _floor_hit(
	space: PhysicsDirectSpaceState3D, p: Vector3, ref_y: float, drop := DROP
) -> Dictionary:
	var top := Vector3(p.x, ref_y + STEP, p.z)
	var bottom := top + Vector3.DOWN * (STEP + drop)
	for i: int in 4:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, bottom))
		if hit.is_empty():
			return hit
		var at: Vector3 = hit["position"]
		# A surface above the feet with something right on top of it is the
		# underside of a stair flight, not a floor: keep searching below it.
		if at.y <= ref_y + 0.05 or not _covered(space, at):
			return hit
		top = at + Vector3.DOWN * 0.01
	return {}


## Floor top above the feet when they are stuck inside a floor slab, else null.
## Inside a slab, a ray up from the feet and a ray down from above hit the same
## surface (its top). Under a table they hit two (underside and top).
static func _sunk_floor(space: PhysicsDirectSpaceState3D, p: Vector3) -> Variant:
	var feet := p + Vector3.UP * 0.02
	var up := space.intersect_ray(
		PhysicsRayQueryParameters3D.create(feet, feet + Vector3.UP * SINK)
	)
	if up.is_empty():
		return null
	var y_up := (up["position"] as Vector3).y
	var top := Vector3(p.x, y_up + 0.3, p.z)
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, feet))
	if down.is_empty() or absf((down["position"] as Vector3).y - y_up) > 0.003:
		return null
	if (down["normal"] as Vector3).y < MAX_SLOPE_Y or _covered(space, down["position"]):
		return null
	return y_up


static func _covered(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var from := at + Vector3.UP * 0.02
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * HEADROOM)
	return not space.intersect_ray(q).is_empty()


## Camera from [pivot] toward [at]: stop in front of the first wall.
static func clip_camera(space: PhysicsDirectSpaceState3D, pivot: Vector3, at: Vector3) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, at))
	if hit.is_empty():
		return at
	var dir := (at - pivot).normalized()
	var p: Vector3 = hit["position"]
	if pivot.distance_to(p) <= CAMERA_GAP:
		return pivot
	return p - dir * CAMERA_GAP
