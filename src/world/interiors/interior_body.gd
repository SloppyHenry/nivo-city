class_name InteriorBody
extends RefCounted
## Player movement indoors. Outdoors the
## [AvatarController] pushes the figure out of lot rectangles; indoors the
## floor collision of the [InteriorRoom] applies: a sphere at hip height slides along
## walls, a ray downward finds the floor (ramp, floor).

const RADIUS := 0.3
## Sphere center above the feet: edges below 0.25 m (threshold, ramp) don't block.
const HIP := 0.55
## The ray searches for the floor from this far above the feet (step height).
## Stair risers in the building models are up to 0.5 m.
const STEP := 0.5
const DROP := 2.0
## Without a floor within [const DROP], the figure falls up to this far.
const FALL := 60.0
## Deepest the feet can be stuck in a floor and still get lifted out.
const SINK := 1.0
## Free height needed above a floor the figure steps up onto.
const HEADROOM := 1.2
## Steeper surfaces (normal.y below this, about 50°) can't be walked up.
const MAX_SLOPE_Y := 0.64
## Camera distance in front of a wall.
const CAMERA_GAP := 0.2

static var _sphere: SphereShape3D = null


## New position for a step from [from] to [to] (y from the floor).
static func move(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Vector3:
	var step := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var at := from
	if step.length() > 0.0001:
		at = _slide(space, from, step)
	# Feet already stuck inside a floor slab (teleport to an estimated height): lift
	# out. Checked at the old position only: after a step the new point may sit in a
	# stair flight or wall edge, and lifting there would climb it.
	var sunk: Variant = null if _stands(space, from) else _sunk_floor(space, from)
	if sunk != null:
		at.y = sunk
		return at
	var hit := _floor_hit(space, at, from.y)
	if hit.is_empty():  # over a stairwell or gap: fall instead of floating
		hit = _floor_hit(space, at, from.y, FALL)
	if hit.is_empty():
		return at
	var y := (hit["position"] as Vector3).y
	if y > from.y + 0.05 and (hit["normal"] as Vector3).abs().y < MAX_SLOPE_Y:
		return from  # wall or steep roof: no climbing
	at.y = y
	return at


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


## True if there is floor right at the feet (also under a thin landing above).
static func _stands(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var hit := _floor_hit(space, p, p.y)
	return not hit.is_empty() and absf((hit["position"] as Vector3).y - p.y) < 0.05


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


## Full step, otherwise per axis (slide along the wall).
static func _slide(space: PhysicsDirectSpaceState3D, from: Vector3, step: Vector3) -> Vector3:
	for s: Vector3 in [step, Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
		if s.length() < 0.0001:
			continue
		var share := _free(space, from, s)
		if share > 0.0:
			return from + s * share
	return from


static func _free(space: PhysicsDirectSpaceState3D, from: Vector3, motion: Vector3) -> float:
	if _sphere == null:
		_sphere = SphereShape3D.new()
		_sphere.radius = RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _sphere
	q.transform = Transform3D(Basis(), from + Vector3.UP * HIP)
	q.motion = motion
	var r := space.cast_motion(q)
	return r[0] if not r.is_empty() else 1.0
