class_name GrassSlope
extends RefCounted
## Grass of [GrassField] on the terrain. It grows where the ground patterns show meadow, by the
## same rule ([method TerrainGround.mix]): not on fields, less in the woods and beside streets,
## and thinner the steeper it is, down to single tufts in the rock. On slopes the patches lie
## along the ground (blades stay upright) and leave the level grid, which would show as steps.

## Slopes (rise per m) between which patches leave the grid.
const SCATTER := Vector2(0.15, 0.5)
## Farthest move from the grid place (m), a bit more than half a grid step.
const MOVE := 0.42
## Patches lower than this (m) are mown lawn: planned, so only steepness counts.
const LAWN_TALL := 0.25


## [param rows] ([GrassField] buffer) with the patches on slopes moved or taken out, and for each
## that is left the ground below it as in [method DrawnGround.plane_at]: [rows, planes].
## [param field]: `CityGroundNative`, keeps them off streets and paving (may be null).
static func scatter(rows: PackedFloat32Array, field: RefCounted) -> Array:
	var planes := PackedVector3Array()
	for i: int in range(0, rows.size(), GrassField.ROW):
		planes.append(DrawnGround.plane_at(rows[i + 3], rows[i + 11]))
	var chances := _chances(rows, planes)
	var kept := PackedVector3Array()
	var gone := PackedInt32Array()
	for k: int in planes.size():
		var i := k * GrassField.ROW
		var plane := planes[k]
		if is_nan(plane.z):
			kept.append(plane)
			continue
		var at := Vector2(rows[i + 3], rows[i + 11])
		if chances[k] < 1.0 and _chance(at * 64.0) >= chances[k]:
			gone.append(i)
			continue
		var steep := sqrt(plane.x * plane.x + plane.y * plane.y)
		if steep > SCATTER.x:
			var to := at + _offset(at) * smoothstep(SCATTER.x, SCATTER.y, steep)
			if field == null or int(field.call(&"grass_at", to)) > 0:
				rows[i + 3] = to.x
				rows[i + 11] = to.y
				plane = DrawnGround.plane_at(to.x, to.y)
		kept.append(plane)
	return [_without(rows, gone), kept]


## Chance of grass for every patch; 1 without the library.
static func _chances(rows: PackedFloat32Array, planes: PackedVector3Array) -> PackedFloat32Array:
	var rule := TerrainGround.mix()
	if rule == null:
		var all := PackedFloat32Array()
		all.resize(planes.size())
		all.fill(1.0)
		return all
	var points := PackedVector4Array()
	var lawn := PackedByteArray()
	points.resize(planes.size())
	lawn.resize(planes.size())
	for k: int in planes.size():
		var i := k * GrassField.ROW
		var p := planes[k]
		var steep := 1.0 - 1.0 / sqrt(1.0 + p.x * p.x + p.y * p.y)
		points[k] = Vector4(rows[i + 3], p.z - TerrainMesh.SINK, rows[i + 11], steep)
		lawn[k] = int(rows[i + 5] < LAWN_TALL)
	return rule.call(&"grass", points, lawn)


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
