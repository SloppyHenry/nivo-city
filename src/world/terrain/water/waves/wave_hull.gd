class_name WaveHull
extends RefCounted
## Hulls of boats and ships for the wave field: a body with the meta [constant META]
## (Vector3: length, width, draught in m) is not a round blob but a box along its heading.
## A boat that wants waves only reports itself through [code]WaterQuery.bodies.report[/code]
## and carries this meta; heading comes from its velocity, standing from its basis.

const META := &"wave_hull"
## Where the bow lies in the body's own frame (Vector3, unit). Without it -z, as in all boat and
## ship models; a body that turns its model round ([BoatNode]) says so here.
const BOW_META := &"wave_bow"
## The boat this player steers (true): it is always among the hulls the field knows.
const OWN_META := &"wave_own"
## The hole a boat wants instead of its whole waterline (Vector4: from, to in m towards the bow
## from the middle, half width, height of its floor): only where that floor is below the water
## now or less than DRY m above it, at least SHORTEST m long. A planing hull is far narrower at
## the water further ahead, there the water must stay. Leaning over (roll in rad), the raised
## side comes in by LEAN_IN m.
const HOLE_META := &"wave_hole"
## Most hulls the field knows at once (the step shader has as many slots).
const MOST := 4
## Disturbance points along the keel at most, and the speed (m/s) where push stops growing.
const POINTS := 6
const SOFT_SPEED := 6.0
const PUSH := 0.003
const BOW := 0.35
const STERN := 0.2
## Hole in the water surface (no water inside the boat): the waterline outline, WATERLINE of
## the hull's length and beam (its box also holds rails and outboard motors), narrowing evenly
## to a point over the front BOW_TAPER of the length and CUT_MARGIN m smaller all round, so the
## water rather reaches under the hull than leaves a gap beside it.
const WATERLINE := Vector2(0.8, 0.88)
const BOW_TAPER := 0.35
const CUT_MARGIN := 0.08
const DRY := 0.06
const SHORTEST := 0.6
const LEAN := Vector2(0.03, 0.08)
const LEAN_IN := 0.13


## Hull size of [param body], or zero when it has none.
static func of(body: Object) -> Vector3:
	if body is Node and (body as Node).has_meta(META):
		return (body as Node).get_meta(META) as Vector3
	return Vector3.ZERO


## Heading (unit, xz) from [param velocity], or the way its bow points when slow.
static func heading(body: Object, velocity: Vector3) -> Vector2:
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.3:
		return flat.normalized()
	return facing(body, Vector2(0, 1))


## [param ships] (entries with a hull) by who gets a slot first: the own boat, then the nearest
## to [param focus]. The field takes the first [constant MOST].
static func in_order(
	ships: Array[WaterOccupants.Entry], focus: Vector2
) -> Array[WaterOccupants.Entry]:
	var far := func(e: WaterOccupants.Entry) -> float:
		if (e.body as Node).get_meta(OWN_META, false):
			return -1.0
		return Vector2(e.pos.x, e.pos.z).distance_squared_to(focus)
	var out := ships.duplicate()
	out.sort_custom(
		func(a: WaterOccupants.Entry, b: WaterOccupants.Entry) -> bool:
			return far.call(a) < far.call(b)
	)
	return out


## Push that keeps growing above [constant SOFT_SPEED] but ever slower, so fast boats stay clean.
static func soft_speed(v: float) -> float:
	return SOFT_SPEED * tanh(v / SOFT_SPEED)


## Drops (x, z, radius m, strength) of a hull [param hull] at [param pos] heading [param dir]
## with speed [param v]: pushed water along the keel, a bow wave left and right, the stern dip.
static func drops(pos: Vector3, dir: Vector2, hull: Vector3, v: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var s := soft_speed(v)
	var beam := hull.y * 0.5
	var size := sqrt(hull.x * hull.y) * minf(hull.z / 0.6, 1.5)
	var n := clampi(ceili(hull.x / maxf(hull.y, 0.5)), 2, POINTS)
	var c := Vector2(pos.x, pos.z)
	var push := (0.002 + PUSH * s) * size / float(n)
	for i: int in n:
		var along := (float(i) / float(n - 1) - 0.5) * hull.x
		var p := c + dir * along
		out.append(Vector4(p.x, p.y, beam * 0.6, push))
	if s < 0.25:
		return out
	# Slow: a small bow wave and a little unrest at the stern; both grow with the speed.
	var fast := smoothstep(1.5, 5.0, s)
	var side := Vector2(-dir.y, dir.x)
	var bow := c + dir * hull.x * 0.5
	var lift := -BOW * PUSH * s * size * (0.25 + 0.75 * fast)
	for k: float in [-1.0, 1.0]:
		var b := bow + side * k * beam * 0.8 - dir * beam * 0.3
		out.append(Vector4(b.x, b.y, beam * (0.35 + 0.35 * fast), lift))
	var stern := c - dir * hull.x * 0.55
	out.append(Vector4(stern.x, stern.y, beam * 0.6, STERN * PUSH * s * size * fast))
	return out


## Shader slot of a hull: centre x, z, half length, half width; its heading for the waves and
## the way the boat faces (for the hole in the surface, [method cut_in]).
static func slot(pos: Vector3, dir: Vector2, hull: Vector3, face := Vector2.ZERO) -> Array[Vector4]:
	var f := dir if face == Vector2.ZERO else face
	return [Vector4(pos.x, pos.z, hull.x * 0.5, hull.y * 0.5), Vector4(dir.x, dir.y, f.x, f.y)]


## The way [param body] faces (unit, xz) from its basis; [param fallback] without one.
static func facing(body: Object, fallback: Vector2) -> Vector2:
	if body is Node3D:
		var node := body as Node3D
		var bow: Vector3 = node.get_meta(BOW_META, Vector3.FORWARD)
		var f := (node.global_basis if node.is_inside_tree() else node.basis) * bow
		var d := Vector2(f.x, f.z)
		if d.length() > 0.01:
			return d.normalized()
	return fallback


## Where [param e]'s body is drawn now (xz); its report may be a step older.
static func drawn_at(e: WaterOccupants.Entry) -> Vector2:
	var at := e.pos
	if e.body is Node3D:
		var node := e.body as Node3D
		at = node.global_position if node.is_inside_tree() else node.position
	return Vector2(at.x, at.z)


## The holes of the hulls among [param entries] for the water shaders (wave_hulls, wave_bows in
## water_waves.gdshaderinc), one column each: (x, z, half length, half beam) of the waterline
## and (bow x, z, level, length of the point). Unused columns are zero.
static func holes(entries: Array[WaterOccupants.Entry], focus: Vector2) -> Array[Projection]:
	var hulls := Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)
	var bows := hulls
	var ships := entries.filter(
		func(e: WaterOccupants.Entry) -> bool: return of(e.body) != Vector3.ZERO
	)
	ships = in_order(ships, focus)
	for i: int in mini(ships.size(), MOST):
		var e: WaterOccupants.Entry = ships[i]
		var face := facing(e.body, heading(e.body, e.velocity))
		var hole := _hole(e, drawn_at(e), face)
		hulls[i] = hole[0]
		bows[i] = Vector4(face.x, face.y, e.level, hole[1].w)
	return [hulls, bows]


## Columns of [method holes] for the body of [param e] at [param at] whose bow points to
## [param face] (level 0): the box it names itself, else the waterline of its hull.
static func _hole(e: WaterOccupants.Entry, at: Vector2, face: Vector2) -> Array[Vector4]:
	var node := e.body as Node3D
	if node == null or not node.has_meta(HOLE_META):
		return _waterline(of(e.body), at, face)
	var box := node.get_meta(HOLE_META) as Vector4
	var xf := node.global_transform if node.is_inside_tree() else node.transform
	var bow: Vector3 = node.get_meta(BOW_META, Vector3.FORWARD)
	var side := Vector2(-face.y, face.x)
	var out := xf.basis.inverse() * Vector3(side.x, 0.0, side.y)
	out = Vector3(out.x, 0.0, out.z).normalized() * box.z
	var tilt := (xf.basis * out).y  # how much higher the floor lies on that side
	# The front end: where the lower side of the floor comes out of the water.
	var low := (xf * (bow * box.x + Vector3.UP * box.w)).y - absf(tilt)
	var high := (xf * (bow * box.y + Vector3.UP * box.w)).y - absf(tilt)
	var front := box.y
	if high > e.level + DRY:
		var part := (e.level + DRY - low) / maxf(high - low, 0.001)
		front = maxf(lerpf(box.x, box.y, clampf(part, 0.0, 1.0)), box.x + SHORTEST)
	var cut := LEAN_IN * smoothstep(LEAN.x, LEAN.y, absf(tilt) / box.z)
	var c := at + face * (box.x + front) * 0.5 - side * signf(tilt) * cut * 0.5
	var half := Vector2((front - box.x) * 0.5, box.z - cut * 0.5)
	half += Vector2.ONE * CUT_MARGIN
	return [Vector4(c.x, c.y, half.x, half.y), Vector4(face.x, face.y, 0.0, 0.001)]


static func _waterline(hull: Vector3, at: Vector2, face: Vector2) -> Array[Vector4]:
	var half := Vector2(hull.x * WATERLINE.x, hull.y * WATERLINE.y) * 0.5
	return [
		Vector4(at.x, at.y, half.x, half.y),
		Vector4(face.x, face.y, 0.0, BOW_TAPER * hull.x),
	]


## True where the hole [param hull], [param bow] (columns of [method holes]) cuts the surface
## away at [param p] (xz); same as field_held() in water_waves.gdshaderinc.
static func in_hole(p: Vector2, hull: Vector4, bow: Vector4) -> bool:
	var o := p - Vector2(hull.x, hull.y)
	var a := o.dot(Vector2(bow.x, bow.y))
	var side := absf(o.dot(Vector2(-bow.y, bow.x)))
	var t := clampf((hull.z - a) / bow.w, 0.0, 1.0)
	return absf(a) < hull.z - CUT_MARGIN and side < hull.w * t - CUT_MARGIN


## The same at offset [param o] (m) from the middle of a ship without a box of its own.
static func cut_in(o: Vector2, face: Vector2, hull: Vector3) -> bool:
	var hole := _waterline(hull, Vector2.ZERO, face)
	return in_hole(o, hole[0], hole[1])


## Light pitch and roll (rad) for a lying boat's picture only, never its collision.
static func rock(t: float, seed: int) -> Vector2:
	var o := float(seed % 97) * 0.37
	return Vector2(sin(t * 0.9 + o) * 0.012, sin(t * 0.63 + o * 1.7) * 0.02)
