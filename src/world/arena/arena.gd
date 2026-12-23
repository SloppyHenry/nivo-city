class_name Arena
extends RefCounted
## The concert arena on the map: a map prop ([constant PROP]) marks the middle of its floor,
## the forecourt lies towards -z. Without the prop there is none. The picture and the walls
## inside are [ArenaHall]; this class knows the place, the same on the server.

const PROP := "konzertarena"
const MODEL := "arena/konzertarena"
## The lot in the hall's space (x, z).
const LOT := Rect2(-66.0, -92.0, 132.0, 170.0)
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
			at.y = float(ground.call(at.x, at.z))
			out.append(Transform3D(Basis(Vector3.UP, deg_to_rad(float(p["rot"]))), at))
	return out


## Outline of the arena at [param xf] in the world (x, z).
static func outline(xf: Transform3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in OUTLINE:
		var q := xf * Vector3(p.x, 0.0, p.y)
		out.append(Vector2(q.x, q.z))
	return out


## Makes the arenas solid for cars and pedestrians.
static func raise(solids: SolidWorld, ground: Callable) -> void:
	for xf: Transform3D in spots(ground):
		solids.add_outline(outline(xf))


## Hours of the game clock since the start, not cut to a day ([method MapEnvironment.hours]).
static func hours(seconds: float, rule: Dictionary = {}) -> float:
	var start := float(rule.get("start", MapEnvironment.START_HOUR))
	return start + seconds * float(rule.get("tempo", 1.0)) / 60.0
