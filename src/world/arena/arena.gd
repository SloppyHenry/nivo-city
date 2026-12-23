class_name Arena
extends RefCounted
## The concert arena on the map: a map prop ([constant PROP]) marks the middle of its floor,
## the forecourt lies towards -z. Without the prop there is none. The picture and the walls
## inside are [ArenaHall]; this class knows the place, the same on the server.

const PROP := "konzertarena"
const MODEL := "arena/konzertarena"
## The lot in the hall's space (x, z).
const LOT := Rect2(-66.0, -92.0, 132.0, 170.0)
## Height of the floors above the ground (m), and into how many parts the lot is measured.
const LIFT := 0.05
const STEPS := 12
## Outline of hall and foyer (x, z), for cars and pedestrians; players go in ([ArenaHall]).
const OUTLINE: Array[Vector2] = [
	Vector2(-15, -67),
	Vector2(15, -67),
	Vector2(41, -54),
	Vector2(46, -36),
	Vector2(50, -8),
	Vector2(48, 30),
	Vector2(38, 50),
	Vector2(19, 55),
	Vector2(-19, 55),
	Vector2(-38, 50),
	Vector2(-48, 30),
	Vector2(-50, -8),
	Vector2(-46, -36),
	Vector2(-41, -54),
]


## Where the map has an arena; [param ground]: `func(x, z) -> float`.
static func spots(ground: Callable) -> Array[Transform3D]:
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	return [] if map == null else spots_in(map.props, ground)


static func spots_in(props: Array, ground: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for p: Dictionary in props:
		if str(p["typ"]) == PROP:
			var at := Vector3(float(p["x"]), 0.0, float(p["z"]))
			var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(p["rot"]))), at)
			xf.origin.y = heights(xf, ground).y + LIFT
			out.append(xf)
	return out


## Lowest and highest ground on the lot at [param xf]. The floors lie above the highest point,
## or the ground would show through them.
static func heights(xf: Transform3D, ground: Callable) -> Vector2:
	var out := Vector2(INF, -INF)
	for i: int in (STEPS + 1) * (STEPS + 1):
		var part := Vector2(i % (STEPS + 1), i / (STEPS + 1)) / float(STEPS)
		var on_lot := LOT.position + LOT.size * part
		var p := xf * Vector3(on_lot.x, 0.0, on_lot.y)
		var y := float(ground.call(p.x, p.z))
		out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


## Outline of the arena at [param xf] in the world (x, z).
static func outline(xf: Transform3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in OUTLINE:
		out.append(_flat(xf, p))
	return out


## The lots of all arenas on the map (x, z): no grass grows there.
static func lots() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for xf: Transform3D in spots(func(_x: float, _z: float) -> float: return 0.0):
		var lot := PackedVector2Array()
		for p: Vector2 in [LOT.position, Vector2(LOT.end.x, LOT.position.y), LOT.end]:
			lot.append(_flat(xf, p))
		lot.append(_flat(xf, Vector2(LOT.position.x, LOT.end.y)))
		out.append(lot)
	return out


static func _flat(xf: Transform3D, p: Vector2) -> Vector2:
	var q := xf * Vector3(p.x, 0.0, p.y)
	return Vector2(q.x, q.z)


## Makes the arenas solid for cars and pedestrians.
static func raise(solids: SolidWorld, ground: Callable) -> void:
	for xf: Transform3D in spots(ground):
		solids.add_outline(outline(xf))


## Hours of the game clock since the start, not cut to a day ([method MapEnvironment.hours]).
static func hours(seconds: float, rule: Dictionary = {}) -> float:
	var start := float(rule.get("start", MapEnvironment.START_HOUR))
	return start + seconds * float(rule.get("tempo", 1.0)) / 60.0
