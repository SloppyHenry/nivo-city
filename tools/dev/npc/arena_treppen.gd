extends SceneTree
## Walks every flight of stairs and every ramp of the furnished concert arena up and down with
## the player's own steps ([InteriorBody]): in the middle and along both edges, straight and at
## an angle into railing and walls, at walking and running speed. The flights are found in the
## collision of the model.
##   godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/npc/arena_treppen.gd
## End: "ARENA TREPPEN ok|FEHLER".

## Step lengths: walking and running at 60 pictures per second, running at 10.
const PACES := {"geh60": 0.03, "renn60": 0.083, "renn10": 0.5}
const ANGLES: Array[float] = [0.0, 30.0, -30.0, 60.0, -60.0]
## Middle of the figure from the edge of the flight when it walks along it (m).
const EDGE := 0.35
## How far before the flight the walk starts and how far behind it has to get (m).
const RUN_UP := 0.5
## Triangles of one slope closer together than this belong to one flight (m).
const JOIN := 1.0
const MIN_HEIGHT := 0.5
## Steeper is no floor, flatter no stairs (normal.y).
const SLOPE := Vector2(InteriorBody.MAX_SLOPE_Y, 0.99)
## Further off the slope than this the figure fell or got lifted (m).
const OFF := 0.6
## Without this much way in so many metres of walking it is stuck (m).
const STUCK := 0.05
const STUCK_WAY := 3.0
## Falling less than this over an open side or edge is no fault (m).
const LEDGE := 2.0
## A flight starts at a floor this close to its end (m), else inside the flight, this far in.
const LANDING := 0.3
const INSET := 0.35
## Way past an open side until the walk ends (m).
const ASIDE := 1.2
## What a walk may end with.
const FINE: Array[String] = ["ok", "seitlich", "kante", "wand"]
## Only the inside of the arena: the outer skin has slopes nobody walks on.
const SKIP: Array[String] = ["arena_huelle", "arena_bogen", "arena_vorplatz"]

var _space: PhysicsDirectSpaceState3D
var _bad := 0
var _count := {}


## One flight: foot and head in its middle, unit vector to its right, half its width.
class Flight:
	var section := ""
	var foot := Vector3.ZERO
	var head := Vector3.ZERO
	var half := 0.0

	func ahead() -> Vector3:
		return Vector3(head.x - foot.x, 0.0, head.z - foot.z).normalized()

	func length() -> float:
		return Vector2(head.x - foot.x, head.z - foot.z).length()

	## Way along, height above the slope and way to the right of [param p].
	func place(p: Vector3) -> Vector3:
		var along := (p - foot).dot(ahead())
		var y := lerpf(foot.y, head.y, clampf(along / length(), 0.0, 1.0))
		return Vector3(along, p.y - y, (p - foot).dot(ahead().cross(Vector3.UP)))


func _initialize() -> void:
	var hall := ArenaHall.new()
	root.add_child(hall)
	hall.build((load(BuildingAssets.path(Arena.MODEL)) as PackedScene).instantiate() as Node3D)
	for room: Node in hall.find_children("Moebel*", "HouseFurniture", true, false):
		while (room as HouseFurniture).waiting() > 0:
			await process_frame
	for i: int in 3:
		await physics_frame
	_space = hall.get_world_3d().direct_space_state
	var flights := _flights(hall)
	for f: Flight in flights:
		if _landing(f, false) or _landing(f, true):
			_check(f)
		else:
			print("Dach, kein Weg: %s %s -> %s" % [f.section, f.foot, f.head])
	print("ARENA %d Treppen und Rampen, %s" % [flights.size(), _count])
	print("ARENA TREPPEN %s" % ("ok" if _bad == 0 and flights.size() > 0 else "FEHLER"))
	quit()


func _check(f: Flight) -> void:
	print("TREPPE %s %s -> %s, breit %.1f" % [f.section, f.foot, f.head, f.half * 2.0])
	var side := maxf(f.half - EDGE, 0.0)
	var results := {}
	var here := {}
	for down: bool in [false, true]:
		for lane: float in [0.0, -side, side]:
			for angle: float in ANGLES:
				for pace: String in PACES:
					var end := _walk(f, down, lane, angle, PACES[pace])
					var kind := end.get_slice(" ", 0)
					_count[kind] = int(_count.get(kind, 0)) + 1
					here[kind] = int(here.get(kind, 0)) + 1
					if kind in FINE:
						continue
					var way := "%s %s" % ["ab" if down else "auf", kind]
					var how := "Spur %.1f, %d°, %s: %s" % [lane, angle, pace, end]
					results[way] = results.get(way, []) + [how]
	print("  ", here)
	for way: String in results:
		_bad += (results[way] as Array).size()
		print("  FEHLT %s, %d mal" % [way, results[way].size()])
		for how: String in (results[way] as Array).slice(0, 4):
			print("    ", how)


## Whether there is a floor to come from at the foot or [param head] of [param f].
func _landing(f: Flight, head: bool) -> bool:
	var end := f.head if head else f.foot
	var y: Variant = InteriorBody.floor_at(
		_space, end + f.ahead() * (RUN_UP if head else -RUN_UP), end.y
	)
	return y != null and absf(float(y) - end.y) < LANDING


## Walks one way. "ok", "seitlich" (left the flight over an open side), "kante" (off a low edge),
## "wand" (held by a wall at one end), "steckt" (on the flight), "faellt" or "kein Start".
func _walk(f: Flight, down: bool, lane: float, angle: float, stride: float) -> String:
	var ahead := f.ahead() * (-1.0 if down else 1.0)
	var from := f.head if down else f.foot
	var back := RUN_UP if _landing(f, down) else -INSET
	var start := from - ahead * back + f.ahead().cross(Vector3.UP) * lane
	var floor_y: Variant = InteriorBody.floor_at(_space, start, from.y)
	if floor_y == null or absf(float(floor_y) - from.y) > InteriorBody.STEP:
		return "kein Start: Boden %s bei %s" % [floor_y, start]
	var at := Vector3(start.x, float(floor_y), start.z)
	var step := ahead.rotated(Vector3.UP, deg_to_rad(angle)) * stride
	var mark := at
	var walked := 0.0
	for i: int in ceili(f.length() * 6.0 / stride):
		var to := InteriorBody.move(_space, at, at + step)
		var place := f.place(to)
		if to.y < at.y - OFF:
			return "%s von %s auf %s" % ["kante" if at.y - to.y < LEDGE else "faellt", at, to]
		at = to
		if place.x < -EDGE if down else place.x > f.length() + EDGE:
			return "ok" if absf(place.y) < OFF else "faellt neben das Ende, bei %s" % at
		if absf(place.z) > f.half + ASIDE:
			return "seitlich"
		walked += stride
		if walked > STUCK_WAY:
			if at.distance_to(mark) < STUCK:
				var on := place.x > RUN_UP and place.x < f.length() - RUN_UP
				return "%s bei %s" % ["steckt" if on else "wand", at]
			mark = at
			walked = 0.0
	return "steckt, zu langsam, bei %s" % at


## All slopes of the collision that lead up at least [constant MIN_HEIGHT].
func _flights(hall: ArenaHall) -> Array[Flight]:
	var out: Array[Flight] = []
	for n: Node in hall.find_children("*", "CollisionShape3D", true, false):
		var shape := (n as CollisionShape3D).shape as ConcavePolygonShape3D
		var section := String(n.get_parent().name)
		if shape == null or SKIP.any(func(s: String) -> bool: return section.begins_with(s)):
			continue
		var xf := (n as CollisionShape3D).global_transform
		for group: PackedVector3Array in _slopes(xf * shape.get_faces()):
			var f := _flight(group)
			f.section = section
			if f.head.y - f.foot.y >= MIN_HEIGHT:
				out.append(f)
	return out


## Corners of the sloping triangles, one list per connected slope.
static func _slopes(faces: PackedVector3Array) -> Array[PackedVector3Array]:
	var planes := {}
	for i: int in range(0, faces.size(), 3):
		var plane := Plane(faces[i], faces[i + 1], faces[i + 2])
		if absf(plane.normal.y) < SLOPE.x or absf(plane.normal.y) > SLOPE.y:
			continue
		plane = plane if plane.normal.y > 0.0 else -plane
		var key := Vector4i((Vector4(plane.x, plane.y, plane.z, plane.d) * 20.0).round())
		planes[key] = planes.get(key, []) + [faces.slice(i, i + 3)]
	var out: Array[PackedVector3Array] = []
	for list: Array in planes.values():
		var groups: Array[PackedVector3Array] = []
		for tri: PackedVector3Array in list:
			var mine := tri
			var others: Array[PackedVector3Array] = []
			for g: PackedVector3Array in groups:
				if _box(g).grow(JOIN / 2.0).intersects(_box(tri).grow(JOIN / 2.0)):
					mine = mine + g
				else:
					others.append(g)
			others.append(mine)
			groups = others
		out.append_array(groups)
	return out


static func _box(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box


static func _flight(points: PackedVector3Array) -> Flight:
	var normal := Plane(points[0], points[1], points[2]).normal
	normal *= signf(normal.y)
	var ahead := -Vector3(normal.x, 0.0, normal.z).normalized()
	var right := ahead.cross(Vector3.UP)
	var low := Vector3(INF, INF, INF)
	var high := -low
	for p: Vector3 in points:
		var q := Vector3(p.dot(ahead), p.y, p.dot(right))
		low = low.min(q)
		high = high.max(q)
	var f := Flight.new()
	var middle := right * (low.z + high.z) / 2.0
	f.foot = ahead * low.x + middle + Vector3.UP * low.y
	f.head = ahead * high.x + middle + Vector3.UP * high.y
	f.half = (high.z - low.z) / 2.0
	return f
