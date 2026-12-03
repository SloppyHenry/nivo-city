extends RefCounted
## B7: Gelände unter Neontal. Kern eben, sanfte Hügel in den Außengegenden, Hafen flach;
## danach werden Stellen geglättet, an denen eine Straße oder ein Gleis zu steil würde
## (Grenzen aus [StreetGrades]). Reine Funktion von Karte und [constant SEED].

const SEED := 7001
const CELL := 8.0
const MARGIN := 120.0
## Halbe Kantenlänge des ebenen Kerns (Kern 452 m plus Rand).
const CORE := 532.0
const FADE := 650.0
const HILL := 11.0
## Anteil der Grenze, bis zu dem Straßen steigen dürfen (Spielraum fürs Neuabtasten).
const SLACK := 0.9
const MAX_ROUNDS := 40


static func build(map: MapData) -> HeightField:
	var f := HeightField.create(map.bounds.grow(MARGIN), CELL)
	var big := _noise(1, 1.0 / 650.0, 3)
	var small := _noise(2, 1.0 / 160.0, 2)
	var soil := _noise(3, 1.0 / 300.0, 2)
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			var h := snappedf(_height(c.x, c.y, big, small), 0.05)
			f.heights[iz * f.cols + ix] = h
			f.soil[iz * f.cols + ix] = _soil(c, h, soil.get_noise_2d(c.x, c.y))
	return f


static func _noise(kind: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = SEED * 31 + kind
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	return n


static func _height(x: float, z: float, big: FastNoiseLite, small: FastNoiseLite) -> float:
	var d := Vector2(maxf(absf(x) - CORE, 0.0), maxf(absf(z) - CORE, 0.0)).length()
	var mask := smoothstep(0.0, FADE, d)
	if mask <= 0.0:
		return 0.0
	# Velahafen (West) liegt auf Meereshöhe, Industrie Ost bleibt flacher.
	var harbor := exp(-pow((x + 730.0) / 260.0, 2.0) - pow((z + 10.0) / 430.0, 2.0))
	var industry := exp(-pow((x - 1180.0) / 700.0, 2.0) - pow((z + 10.0) / 520.0, 2.0))
	var zone := (1.0 - 0.75 * harbor) * (1.0 - 0.4 * industry)
	var n01 := 0.5 + 0.5 * big.get_noise_2d(x, z)
	var h := HILL * pow(n01, 1.4) + 1.5 * small.get_noise_2d(x, z)
	# Sanfter Anstieg nach Süden (Südstadt) und nach Westen (Brückenviertel).
	h += 7.0 * smoothstep(350.0, 1300.0, z) + 5.0 * smoothstep(-600.0, -1000.0, x)
	return maxf(h * mask * zone, 0.0)


static func _soil(p: Vector2, h: float, n: float) -> int:
	if absf(p.x) < CORE and absf(p.y) < CORE:
		return HeightField.Soil.WIESE
	if h > 6.0 and n > 0.05:
		return HeightField.Soil.WALD
	if p.x > 1000.0 and n > 0.25:
		return HeightField.Soil.OEDLAND
	if n < -0.2:
		return HeightField.Soil.FELD
	return HeightField.Soil.WIESE


## Glättet das Gelände dort, wo Straßen/Gleise über ihrer Grenze liegen. Liefert die Runden.
static func limit_grades(map: MapData, f: HeightField) -> int:
	var plan := MapPlan.to_plan(map, GroundHeight.new())
	var limits: Array[float] = (
		plan.max_grade if not plan.max_grade.is_empty() else StreetGrades.MAX_GRADE
	)
	for round_i: int in MAX_ROUNDS:
		var bad := _violations(plan, f, limits)
		if bad.is_empty():
			return round_i
		for p: Vector2 in bad:
			_smooth(f, p, 100.0)
	return MAX_ROUNDS


## Mittelpunkte der Teilstrecken, die zu steil sind.
static func _violations(
	plan: StreetPlanData, f: HeightField, limits: Array[float]
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var lines: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		lines.append(r)
	for r: StreetPlanData.Poly in plan.tracks:
		lines.append(r)
	for item: StreetPlanData.Poly in lines:
		var pts := TerrainFollow.profile(item.points, f)
		var limit := limits[clampi(item.cls, 0, limits.size() - 1)] * SLACK
		for j: int in pts.size() - 1:
			var run := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).length()
			if run > 1e-6 and absf(pts[j + 1].y - pts[j].y) / run > limit:
				out.append(Vector2(pts[j].x + pts[j + 1].x, pts[j].z + pts[j + 1].z) * 0.5)
	return out


static func _smooth(f: HeightField, p: Vector2, radius: float) -> void:
	var c := f.cell_of(p.x, p.y)
	var span := ceili(radius / f.cell)
	var src := f.heights.duplicate()
	for iz: int in range(c.y - span, c.y + span + 1):
		for ix: int in range(c.x - span, c.x + span + 1):
			if ix < 1 or iz < 1 or ix >= f.cols - 1 or iz >= f.rows - 1:
				continue
			var d := f.center_of(ix, iz).distance_to(p)
			if d > radius:
				continue
			var sum := 0.0
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					sum += src[(iz + dz) * f.cols + ix + dx]
			var w := 1.0 - smoothstep(0.0, radius, d)
			var at := iz * f.cols + ix
			f.heights[at] = lerpf(src[at], sum / 9.0, w)


## Größte Steigung je Klasse nach dem Anwenden des Geländes: Verstöße gegen die Grenzen.
static func violations_after(map: MapData, f: HeightField) -> Array[String]:
	var plan := MapPlan.to_plan(map, GroundHeight.new())
	var follow := TerrainFollow.new()
	follow.set_field(f)
	follow.apply(plan)
	var limits: Array[float] = (
		plan.max_grade if not plan.max_grade.is_empty() else StreetGrades.MAX_GRADE
	)
	return StreetGrades.plan_violations(plan, limits)
