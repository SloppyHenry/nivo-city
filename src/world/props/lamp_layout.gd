class_name LampLayout
extends RefCounted
## Lamp positions as same-index arrays – pure, testable. Filled by
## [GraphLampLayout]; [StreetLamps] builds poles,
## heads, ground spots and the light budget from them.

## Laternenart (A1.2): Standard, Doppellaterne, alte Laterne.
enum Kind { STANDARD, DOUBLE, OLD }

## Base points of the poles.
var positions: Array[Vector3] = []
## true = warm lamp, false = cool; alternates in creation order.
var warm: Array[bool] = []
## Color per lamp: [constant NeonPalette.LAMP_WARM] or
## [constant NeonPalette.LAMP_COOL], same index as [member positions].
var colors: Array[Color] = []
## Type per lamp (GLB pole), same index as [member positions].
var kinds: Array[Kind] = []
## Direction per lamp the arm points to (toward the roadway center).
var facings: Array[Vector3] = []


## Append a lamp; the color alternates warm/cool.
func add(point: Vector3, facing: Vector3, kind: Kind) -> void:
	var is_warm: bool = positions.size() % 2 == 0
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_COOL)
	kinds.append(kind)
	facings.append(facing)


## Anzahl aller Laternen.
func count() -> int:
	return positions.size()
