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
## Lamp indices per grid cell of [constant CELL] m (for [method has_near]).
var _cells: Dictionary = {}


## Append a lamp; three of four are warm, the fourth warm white (no cool light).
func add(point: Vector3, facing: Vector3, kind: Kind) -> void:
	var is_warm: bool = positions.size() % 4 != 1
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_SOFT)
	kinds.append(kind)
	facings.append(facing)
	var c := _cell(point)
	if not _cells.has(c):
		_cells[c] = PackedInt32Array()
	var ids: PackedInt32Array = _cells[c]
	ids.append(positions.size() - 1)
	_cells[c] = ids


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
