class_name TerrainStroke
extends RefCounted
## One brush stroke: stamps along the mouse path and remembers the touched area.
## Raise, lower, smooth, plateau, noise and erosion are dosed by the held time (also while
## the mouse rests), so mouse speed no longer changes the result; the held time of a frame is
## split over its stamps. Slope recomputes the band from the start point on every move.

## Held time of the first stamp on press in s.
const FIRST_DOSE := 1.0 / 60.0
## Longest frame that still counts fully (a hitch must not dump a big dose at once).
const MAX_FRAME := 0.1
const TIMED: Array[int] = [
	TerrainBrush.Mode.HEBEN,
	TerrainBrush.Mode.SENKEN,
	TerrainBrush.Mode.GLAETTEN,
	TerrainBrush.Mode.PLATEAU,
	TerrainBrush.Mode.RAUSCHEN,
	TerrainBrush.Mode.EROSION,
]

var brush: TerrainBrush
## Changed area of the stroke (world xz); valid when [member has_touch].
var touch := Rect2()
var has_touch := false
## Duration of the last frame's stamps in ms.
var last_ms := 0.0

var _last := Vector2.ZERO
var _t := 0


## Starts a stroke at [param p] (target height = terrain height there).
func begin(p: Vector2, seed_value: int = -1) -> void:
	var f := brush.field
	has_touch = false
	brush.target = f.height_at(p.x, p.y)
	brush.sculpt.begin(f, p, seed_value)
	_last = p
	_t = Time.get_ticks_usec()
	_run([p], FIRST_DOSE)


## Continues the stroke to [param p]; true if heights changed. [param dt] < 0: measured.
func tick(p: Vector2, dt: float = -1.0) -> bool:
	var now := Time.get_ticks_usec()
	if dt < 0.0:
		dt = float(now - _t) / 1e6
	_t = now
	var timed := int(brush.mode) in TIMED
	if p == _last and not timed:
		return false
	if brush.mode == TerrainBrush.Mode.HANG:
		_last = p
		return _run([p], 0.0)
	var gap := maxf(brush.radius * 0.35, 4.0)
	var steps := maxi(1, ceili(_last.distance_to(p) / gap))
	var pts: Array[Vector2] = []
	for k: int in range(1, steps + 1):
		pts.append(_last.lerp(p, float(k) / steps))
	_last = p
	return _run(pts, minf(dt, MAX_FRAME))


func _run(pts: Array[Vector2], dt: float) -> bool:
	var t0 := Time.get_ticks_usec()
	var f := brush.field
	var changed := false
	brush.dose = dt / float(pts.size())
	for p: Vector2 in pts:
		var box := brush.stamp(p)
		if box.size.x <= 0:
			continue
		var r := Rect2(f.origin + Vector2(box.position) * f.cell, Vector2(box.size) * f.cell)
		touch = touch.merge(r) if has_touch else r
		has_touch = true
		changed = true
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return changed
