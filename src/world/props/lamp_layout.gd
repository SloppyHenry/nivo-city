class_name LampLayout
extends RefCounted
## Lamp positions as same-index arrays – pure, testable. Filled by
## [GraphLampLayout]; [StreetLamps] builds poles,
## heads, ground spots and the light budget from them.

## Laternenart (A1.2): Standard, Doppellaterne, alte Laterne.
enum Kind { STANDARD, DOUBLE, OLD, BOX }

## Cell size of the neighbour grid (m); must be at least the largest checked distance.
const CELL := 8.0
## Largest lift of a pole foot onto the terrain (m); deeper = tunnel.
const MAX_LIFT := 2.5

## Samples of the street on each side of a lamp ([method lie_of]).
const LIE_STEPS := 4

## Base points of the poles.
var positions: Array[Vector3] = []
## true = warm lamp, false = warm white; every fourth lamp (1, 5, 9 …) is warm white.
var warm: Array[bool] = []
## Color per lamp: [constant NeonPalette.LAMP_WARM] or
## [constant NeonPalette.LAMP_SOFT], same index as [member positions].
var colors: Array[Color] = []
## Type per lamp (GLB pole), same index as [member positions].
var kinds: Array[Kind] = []
## Direction per lamp the arm points to (toward the roadway center).
var facings: Array[Vector3] = []
## Lie of the street at the lamp ([method lie_of]), same index as [member positions].
var lies: Array[Vector3] = []
## Lamp indices per grid cell of [constant CELL] m (for [method has_near]).
var _cells: Dictionary = {}


## Append a lamp; three of four are warm, the fourth warm white (no cool light).
## [param lie]: [method lie_of] the street; level without one.
func add(point: Vector3, facing: Vector3, kind: Kind, lie := Vector3.ZERO) -> void:
	var is_warm: bool = positions.size() % 4 != 1
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_SOFT)
	kinds.append(kind)
	facings.append(facing)
	lies.append(lie)
	var c := _cell(point)
	if not _cells.has(c):
		_cells[c] = PackedInt32Array()
	var ids: PackedInt32Array = _cells[c]
	ids.append(positions.size() - 1)
	_cells[c] = ids


## Lie of the street around arc [param s] of the line [param points], up to [param reach] m away:
## rise per m in x and z, and in y how far a flat disk with that rise has to be lifted so that
## it stays above the street on a hilltop or in a dip.
static func lie_of(points: Array[Vector3], s: float, reach: float) -> Vector3:
	var middle: Array = StreetMesher.point_at(points, s)
	var y: float = (middle[0] as Vector3).y
	var along: Vector2 = middle[1]
	var rises: Array[Vector2] = []
	for k: int in range(-LIE_STEPS, LIE_STEPS + 1):
		var way := reach * k / LIE_STEPS
		var at: Vector3 = StreetMesher.point_at(points, maxf(s + way, 0.0))[0]
		var there := Vector2(at.x - middle[0].x, at.z - middle[0].z).dot(along)
		rises.append(Vector2(there, at.y - y))
	var sum := Vector2.ZERO
	for p: Vector2 in rises:
		sum += Vector2(p.x * p.x, p.x * p.y)
	var grade := sum.y / sum.x if sum.x > 1e-6 else 0.0
	var lift := 0.0
	for p: Vector2 in rises:
		lift = maxf(lift, p.y - grade * p.x)
	return Vector3(along.x * grade, lift, along.y * grade)


## Whether a lamp already stands closer than [dist] (xz, at most [constant CELL]) to [point].
func has_near(point: Vector3, dist: float) -> bool:
	var c := _cell(point)
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for i: int in _cells.get(c + Vector2i(dx, dz), PackedInt32Array()):
				var q := positions[i]
				if Vector2(q.x - point.x, q.z - point.z).length_squared() < dist * dist:
					return true
	return false


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Lifts sunken pole feet onto [ground] (the sidewalk lies higher than the
## centerline on a cross slope); bridges stay, tunnels deeper than
## [constant MAX_LIFT] stay too.
func lift_to(ground: GroundHeight) -> void:
	for i: int in positions.size():
		var p := positions[i]
		var g := ground.height_at(p.x, p.z)
		if g > p.y and g - p.y < MAX_LIFT:
			positions[i] = Vector3(p.x, g, p.z)


## Anzahl aller Laternen.
func count() -> int:
	return positions.size()
