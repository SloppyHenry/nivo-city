class_name GrassSlope
extends RefCounted
## Grass of [GrassField] on slopes. The patches stand on a level grid; on a hillside that grid
## shows as steps, one row above the other. So patches lie along the slope (blades stay
## upright), leave their grid places the more the steeper it is, and get fewer in clumps until
## bare earth is left.

## Slopes (rise per m): patches leave the grid from-to, get fewer from-to.
const SCATTER := Vector2(0.15, 0.5)
const THIN := Vector2(0.3, 1.0)
## Farthest move from the grid place (m), a bit more than half a grid step.
const MOVE := 0.42
## Limit for the mix of clump and chance where it is steep (0.34 leaves about a fifth of the
## patches, as middle values are frequent), and the slope without any grass.
const LEAST := 0.34
const BARE := 1.4
## Size of the clumps (m) and their weight against single patches.
const CLUMP := 2.6
const CLUMP_WEIGHT := 0.6


## [param rows] ([GrassField] buffer) with the patches on slopes moved or taken out, and for each
## that is left the ground below it as in [method DrawnGround.plane_at]: [rows, planes].
## [param field]: `CityGroundNative`, keeps them off streets and paving (may be null).
static func scatter(rows: PackedFloat32Array, field: RefCounted) -> Array:
	var planes := PackedVector3Array()
	var gone := PackedInt32Array()
	for i: int in range(0, rows.size(), GrassField.ROW):
		var x := rows[i + 3]
		var z := rows[i + 11]
		var plane := DrawnGround.plane_at(x, z)
		var steep := sqrt(plane.x * plane.x + plane.y * plane.y)
		if steep > SCATTER.x:
			var at := Vector2(x, z)
			if not stays(at, steep):
				gone.append(i)
				continue
			var move := _offset(at) * smoothstep(SCATTER.x, SCATTER.y, steep)
			if field == null or int(field.call(&"grass_at", at + move)) > 0:
				rows[i + 3] = x + move.x
				rows[i + 11] = z + move.y
				plane = DrawnGround.plane_at(rows[i + 3], rows[i + 11])
		planes.append(plane)
	return [_without(rows, gone), planes]


## [param rows] without the patches that start at [param gone] (rising).
static func _without(rows: PackedFloat32Array, gone: PackedInt32Array) -> PackedFloat32Array:
	if gone.is_empty():
		return rows
	var out := PackedFloat32Array()
	var from := 0
	for i: int in gone:
		if i > from:
			out.append_array(rows.slice(from, i))
		from = i + GrassField.ROW
	out.append_array(rows.slice(from))
	return out


## Does the patch meant for [param at] grow on ground as steep as [param steep] (rise per m)?
static func stays(at: Vector2, steep: float) -> bool:
	if steep <= THIN.x:
		return true
	if steep >= BARE:
		return false
	var share := lerpf(1.0, LEAST, smoothstep(THIN.x, THIN.y, steep))
	return lerpf(_chance(at * 64.0), _clump(at / CLUMP), CLUMP_WEIGHT) < share


## Lays the patch whose numbers start at [param i] along [param slope] (rise per m in x and z).
static func lay(rows: PackedFloat32Array, i: int, slope: Vector2) -> void:
	rows[i + 4] = slope.x * rows[i] + slope.y * rows[i + 8]
	rows[i + 6] = slope.x * rows[i + 2] + slope.y * rows[i + 10]


static func _offset(at: Vector2) -> Vector2:
	var h := hash(Vector2i((at * 64.0).round()) + Vector2i(7919, 0))
	var turn := float(h & 0xFFFF) / 65535.0 * TAU
	return Vector2.from_angle(turn) * MOVE * sqrt(float((h >> 16) & 0xFFFF) / 65535.0)


## Fixed value 0..1 of a place, so the same place always looks the same.
static func _chance(p: Vector2) -> float:
	return float(hash(Vector2i(p.round())) & 0xFFFF) / 65535.0


## Soft noise 0..1, one value per 1 x 1.
static func _clump(p: Vector2) -> float:
	var c := p.floor()
	var f := p - c
	var top := lerpf(_chance(c), _chance(c + Vector2.RIGHT), f.x)
	var low := lerpf(_chance(c + Vector2.DOWN), _chance(c + Vector2.ONE), f.x)
	return lerpf(top, low, f.y)
