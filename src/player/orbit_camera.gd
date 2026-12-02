class_name OrbitCamera
extends Camera3D
## Verfolgerkamera zu Fuß: frei um die Figur drehbar, Höhenwinkel begrenzt, Abstand mit dem
## Mausrad. Vor Gebäuden und über dem Boden verkürzt sie den Abstand.

## Blickwinkel nach unten bzw. oben (rad).
const PITCH_MIN := -PI / 3.0
const PITCH_MAX := PI * 2.0 / 9.0
const PITCH_START := -0.22
const DIST_MIN := 2.0
const DIST_MAX := 8.0
const DIST_START := 4.5
const ZOOM_STEP := 0.5
## Blickpunkt über den Füßen der Figur.
const PIVOT_HEIGHT := 1.4
## Abstand zu Wänden und kleinste Höhe der Kamera.
const WALL_GAP := 0.25
const MIN_HEIGHT := 0.25
const MIN_CLIPPED := 0.3
## Wie schnell der Abstand nach einem Hindernis wieder wächst.
const GROW_RATE := 6.0

## Blickrichtung um y; 0 = nach +z.
var yaw: float = 0.0
## Blickwinkel; negativ schaut nach unten.
var pitch: float = PITCH_START
## Gewünschter Abstand (Mausrad).
var distance: float = DIST_START
var _current: float = DIST_START


## Dreht um [param turn] (rechts positiv) und hebt den Blick um [param up].
func look(turn: float, up: float) -> void:
	yaw = wrapf(yaw - turn, -PI, PI)
	pitch = clampf(pitch + up, PITCH_MIN, PITCH_MAX)


func zoom(steps: float) -> void:
	distance = clampf(distance + steps * ZOOM_STEP, DIST_MIN, DIST_MAX)


## Hinter die Figur mit Blickrichtung [param p_yaw] setzen.
func reset_behind(p_yaw: float) -> void:
	yaw = p_yaw
	pitch = PITCH_START
	_current = distance


## Blickrichtung (3D, Länge 1).
func view_direction() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## Stellt die Kamera um [param pivot]; [param delta] 0 setzt sofort.
func follow(pivot: Vector3, lots: Array[Rect2], delta: float) -> void:
	var back := -view_direction()
	var free := free_distance(pivot, back, distance, lots)
	if delta <= 0.0 or free < _current:
		_current = free
	else:
		_current = lerpf(_current, free, 1.0 - exp(-GROW_RATE * delta))
	var at := pivot + back * _current
	if is_inside_tree():
		global_position = at
		look_at(at - back, Vector3.UP)


## Freier Abstand von [param pivot] in Richtung [param back], höchstens [param wanted].
static func free_distance(
	pivot: Vector3, back: Vector3, wanted: float, lots: Array[Rect2]
) -> float:
	var share := 1.0
	var end := pivot + back * wanted
	if end.y < MIN_HEIGHT:
		share = (pivot.y - MIN_HEIGHT) / (pivot.y - end.y)
	var from := Vector2(pivot.x, pivot.z)
	var to := Vector2(end.x, end.z)
	var span := Rect2(from, Vector2.ZERO).expand(to).grow(WALL_GAP)
	for lot: Rect2 in lots:
		if not span.intersects(lot):
			continue
		share = minf(share, entry_share(from, to, lot.grow(WALL_GAP)))
	return maxf(wanted * share, MIN_CLIPPED)


## Anteil der Strecke bis zum Eintritt in [param box]; 1, wenn sie vorbeiführt oder darin
## beginnt.
static func entry_share(from: Vector2, to: Vector2, box: Rect2) -> float:
	if box.has_point(from):
		return 1.0
	var way := to - from
	var near := 0.0
	var far := 1.0
	for axis: int in 2:
		if absf(way[axis]) < 1e-6:
			if from[axis] < box.position[axis] or from[axis] > box.end[axis]:
				return 1.0
			continue
		var a := (box.position[axis] - from[axis]) / way[axis]
		var b := (box.end[axis] - from[axis]) / way[axis]
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
	return near if near <= far else 1.0
