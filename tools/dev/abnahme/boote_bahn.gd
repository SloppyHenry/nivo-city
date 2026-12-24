extends RefCounted
## Finds a curved boat course on deep water for boote_part.gd, without a picture: a whole circle
## if one fits, else an arc of 90°. Every point of the course is checked with the hull's corners.

## Open water between hull and land (m).
const CLEAR := 2.0
const RADIUS := 6.0
const SPEED := 3.0
const DEEP := 1.0
const REACH := 40.0
const GRID := 2.0


static func _deep(q: Vector2) -> bool:
	var w := WaterQuery.at(Vector3(q.x, 0, q.y))
	return w.wet() and w.level - w.bed > DEEP


## True if the hull [param hull] fits on deep water at [param p] heading [param yaw].
static func fits(p: Vector2, yaw: float, hull: Vector3) -> bool:
	var f := Vector2(sin(yaw), cos(yaw))
	var s := Vector2(-f.y, f.x)
	# Hull points and, CLEAR m further out, a ring that must be open water too.
	for a: float in [-0.5, 0.0, 0.5]:
		for b: float in [-0.5, 0.5]:
			var q := p + f * hull.x * a + s * hull.y * b
			if not _deep(q) or not _deep(q + (q - p).normalized() * CLEAR):
				return false
	for k: float in [-1.0, 1.0]:
		if not _deep(p + f * k * (hull.x * 0.5 + CLEAR)):
			return false
	return true


## Checks a course from [param start] heading [param yaw], turning [param turn] rad over its
## whole length; returns true when every 0.5 m of it fits.
static func course_fits(start: Vector2, yaw: float, turn: float, hull: Vector3) -> bool:
	var length := absf(turn) * RADIUS
	var steps := int(length / 0.5)
	var p := start
	var y := yaw
	var per := turn / float(steps)
	for i: int in steps + 1:
		if not fits(p, y, hull):
			return false
		y += per
		p += Vector2(sin(y), cos(y)) * 0.5
	return true


## {start, yaw, turn (rad/s), secs, kind} of a curve near [param around], or {} if none fits.
static func find(around: Vector2, hull: Vector3) -> Dictionary:
	for kind: Array in [["kreis", TAU], ["bogen", PI / 2]]:
		var n := int(REACH / GRID)
		for gy: int in range(-n, n + 1):
			for gx: int in range(-n, n + 1):
				var c := around + Vector2(gx, gy) * GRID
				if not _deep(c):
					continue
				for h: int in 8:
					for sgn: float in [-1.0, 1.0]:
						var yaw := h * TAU / 8.0
						var turn: float = sgn * float(kind[1])
						if course_fits(c, yaw, turn, hull):
							var secs := absf(turn) * RADIUS / SPEED
							return {
								"start": c,
								"yaw": yaw,
								"turn": turn / secs,
								"secs": secs,
								"kind": kind[0]
							}
	return {}


## Coarse map of the water around [param p]: # deep, ~ shallow, . dry; rows north to south.
static func map(p: Vector2) -> String:
	var rows := PackedStringArray()
	for y: int in range(-int(REACH), int(REACH) + 1, 4):
		var row := ""
		for x: int in range(-int(REACH), int(REACH) + 1, 4):
			var w := WaterQuery.at(Vector3(p.x + x, 0, p.y + y))
			row += "#" if w.wet() and w.level - w.bed > DEEP else ("~" if w.wet() else ".")
		rows.append(row)
	return "\n".join(rows)
