extends RefCounted
## Ground of the airport of Neontal: level where it is paved or built on, softly and unevenly up or
## down to the hills around it. Beside older streets the ground keeps its height.

const Site := preload("res://tools/dev/karten/flughafen_plan.gd")
## Height of the airport (m): as much is dug away as is filled up.
const LEVEL := 6.0
## So far (m) beyond the outline it is still level: the heights are eight metres apart.
const MARGIN := 10.0
## Usual length of the slope beside the level ground and how much it varies (m).
const SLOPE := 60.0
const UNEVEN := 22.0
## The ground of older streets stays up to here and counts no more beyond (m).
const STREET_NEAR := 14.0
const STREET_FAR := 60.0
## No field or forest this near to the level ground (m).
const CLEARED := 12.0


## Levels [param f]; [param streets]: lines of the older streets. Returns what was moved.
static func level(f: HeightField, streets: Array[PackedVector2Array]) -> String:
	if is_level(f):
		return "ground is level already"
	var noise := FastNoiseLite.new()
	noise.seed = 500
	noise.frequency = 1.0 / 80.0
	var near := streets.filter(
		func(line: PackedVector2Array) -> bool:
			for p: Vector2 in line:
				if p.distance_to(Site.MIDDLE) < 600.0:
					return true
			return false
	)
	var cut := 0.0
	var fill := 0.0
	var most := 0.0
	for i: int in f.heights.size():
		var p := f.center_of(i % f.cols, i / f.cols)
		var d := maxf(Site.distance(p) - MARGIN, 0.0)
		if d > SLOPE + UNEVEN:
			continue
		if d < CLEARED:
			f.soil[i] = HeightField.Soil.WIESE
		var slope := SLOPE + UNEVEN * noise.get_noise_2d(p.x, p.y) * 1.6
		var share := 1.0 - smoothstep(0.0, slope, d)
		if d > 0.0:
			share *= smoothstep(STREET_NEAR, STREET_FAR, _gap(p, near))
		var move := (LEVEL - f.heights[i]) * share
		f.heights[i] += move
		most = maxf(most, absf(move))
		if move > 0.0:
			fill += move * f.cell * f.cell
		else:
			cut -= move * f.cell * f.cell
	return "cut=%d m³ fill=%d m³ most=%.1f m" % [cut, fill, most]


static func _gap(p: Vector2, lines: Array) -> float:
	var best := INF
	for line: PackedVector2Array in lines:
		for i: int in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			best = minf(best, p.distance_to(q))
	return best


## Whether the ground was levelled before: the slopes must not be laid twice.
static func is_level(f: HeightField) -> bool:
	for i: int in f.heights.size():
		var p := f.center_of(i % f.cols, i / f.cols)
		if Site.distance(p) == 0.0 and not is_equal_approx(f.heights[i], LEVEL):
			return false
	return true
