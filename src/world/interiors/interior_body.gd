class_name InteriorBody
extends RefCounted
## Bewegung der Spielfigur drinnen (GI Phase B). Draußen schiebt der
## [AvatarController] die Figur aus Grundstücks-Rechtecken; drinnen gilt die
## Etagen-Kollision des [InteriorRoom]: eine Kugel in Hüfthöhe gleitet an
## Wänden entlang, ein Strahl nach unten findet den Boden (Rampe, Etage).

const RADIUS := 0.3
## Kugelmitte über den Füßen: Kanten unter 0,25 m (Schwelle, Rampe) stören nicht.
const HIP := 0.55
## Von so weit über den Füßen sucht der Strahl den Boden (Stufenhöhe).
const STEP := 0.5
const DROP := 2.0
## Abstand der Kamera vor einer Wand.
const CAMERA_GAP := 0.2

static var _sphere: SphereShape3D = null


## Neue Lage für einen Schritt von [from] nach [to] (y aus dem Boden).
static func move(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Vector3:
	var step := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var at := from
	if step.length() > 0.0001:
		at = _slide(space, from, step)
	var y: Variant = floor_at(space, at, from.y)
	at.y = from.y if y == null else float(y)
	return at


## Bodenhöhe unter [p], gesucht ab [ref_y] + [const STEP]; null ohne Boden.
static func floor_at(space: PhysicsDirectSpaceState3D, p: Vector3, ref_y: float) -> Variant:
	var top := Vector3(p.x, ref_y + STEP, p.z)
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (STEP + DROP))
	var hit := space.intersect_ray(q)
	return null if hit.is_empty() else (hit["position"] as Vector3).y


## Kamera von [pivot] Richtung [at]: vor der ersten Wand stehen bleiben.
static func clip_camera(space: PhysicsDirectSpaceState3D, pivot: Vector3, at: Vector3) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, at))
	if hit.is_empty():
		return at
	var dir := (at - pivot).normalized()
	var p: Vector3 = hit["position"]
	if pivot.distance_to(p) <= CAMERA_GAP:
		return pivot
	return p - dir * CAMERA_GAP


## Ganzer Schritt, sonst je Achse einzeln (an der Wand entlang gleiten).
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
