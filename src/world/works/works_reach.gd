class_name WorksReach
extends RefCounted
## Which of the machines of the works somebody means with the use key.

## Somebody who looks this straight at a button or at the `auge` of a machine means it, and not the
## seat in front of it (radians).
const MEANT := 0.16
## Metres such a machine counts as: nearer than any seat, whose cushion is taken off its distance.
const CLOSE := -0.7


## The machine of [param near] whose desk somebody at [param at] can reach ([param limit]: metres
## aside and up), null without one. Of buttons that lie side by side (`zeigen`) the one nearest to
## the middle of the picture of [param cam] counts.
static func pick(
	near: Array[WorksMachines.Machine], cam: Camera3D, at: Vector3, limit: Vector2
) -> WorksMachines.Machine:
	var best := limit.x
	var closest := limit.x
	var aside := INF
	var out: WorksMachines.Machine = null
	var button: WorksMachines.Machine = null
	for m: WorksMachines.Machine in near:
		var way := m.desk() - at
		var far := Vector2(way.x, way.z).length()
		if absf(way.y) >= limit.y or far >= limit.x or m.verb().is_empty():
			continue
		if not bool(m.plan.get("zeigen", false)):
			if far < best:
				best = far
				out = m
			continue
		closest = minf(closest, far)
		var off := off_view(cam, m.desk())
		if off < aside:
			aside = off
			button = m
	return button if button != null and closest <= best else out


## Metres to [param m], for whoever shares the use key with it; less than any seat while [param cam]
## looks at it.
static func distance(m: WorksMachines.Machine, cam: Camera3D, at: Vector3) -> float:
	var way := m.desk() - at
	var far := Vector2(way.x, way.z).length()
	var eye := m.desk()
	if m.plan.has("auge"):
		eye = m.place * WorksState.vec(m.plan["auge"])
	elif not bool(m.plan.get("zeigen", false)):
		return far
	return minf(far, CLOSE) if cam != null and off_view(cam, eye) < MEANT else far


## Angle between the view of [param cam] and [param at]; 0 without a camera.
static func off_view(cam: Camera3D, at: Vector3) -> float:
	if cam == null:
		return 0.0
	var view := cam.global_transform if cam.is_inside_tree() else cam.transform
	return (-view.basis.z).angle_to(at - view.origin)
