class_name WaterPlannerRegion
extends RefCounted
## Reiner Planer für die Gewässer der großen Karte (W1.4): Flussbänder entlang
## des Wasserpegels mit 1 m Uferstreifen, Seen als flache Polygone auf Pegelhöhe,
## der Schleierfall als senkrechte Leuchtfläche mit Gischt-Kisten am Fuß.
## Keine Nodes; das Rendern übernimmt WaterSurfaces.

## Uferstreifen je Seite in m; er liegt BANK_LIFT über dem Wasser.
const BANK := 1.0
const BANK_LIFT := 0.25
## Mindesttiefe: das Wasser liegt nie unter dem Gelände (Quellbereiche).
const MIN_DEPTH := 0.3
## Seen liegen um diese Kante über dem Pegel, damit sie nicht im Becken kleben.
const LAKE_LIFT := 0.08
## Pegelsprung, ab dem eine Flussstrecke der Wasserfall ist (kein Band).
const FALL_DROP := 20.0
## Maximaler Abstand, in dem ein Fluss-Punkt als Fall-Marke gilt.
const FALL_MATCH := 30.0
const DEFAULT_FALL_WIDTH := 24.0
const FOAM_COUNT := 26
const FOAM_SEED := 4242
const FOAM_SPREAD := 9.0
## Raster der Prüfpunkte: Flüsse alle 20 m, Seen alle 25 m. Der Uferabstand der
## See-Proben ist 35 m: das Höhenraster ist 20 m grob, erst ab dieser Distanz
## liegen alle vier Raster-Ecken eines Punktes sicher innerhalb des Sees.
const SAMPLE_STEP := 20.0
const LAKE_STEP := 25.0
const LAKE_INSET := 35.0


## Eine Dreieckfläche mit Eckpunkten, Normalen und Farben.
class Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()


## Der komplette Wasserplan: Bänder, Ufer, Seen, Kühlsee, Fallfläche, Gischt.
class Plan:
	extends RefCounted
	var water := Surface.new()
	var banks := Surface.new()
	var lakes := Surface.new()
	var toxic := Surface.new()
	var fall := Surface.new()
	var foam: Array[AABB] = []


## Plant alle Gewässer der Karte.
static func plan(data: WorldMapData, field: HeightField) -> Plan:
	var plan := Plan.new()
	for river: WorldMapTypes.River in data.rivers:
		_add_river(river, field, plan)
	for lake: WorldMapTypes.Lake in data.lakes:
		_add_lake(lake, plan)
	if data.waterfall != null:
		_add_fall(data, field, plan)
	return plan


## Die Wasserhöhe in Spielkoordinaten: Pegel, mindestens MIN_DEPTH über Gelände.
static func water_y(field: HeightField, level: float, x: float, z: float) -> float:
	return maxf(level - HeightField.DATUM, field.world_y(x, z) + MIN_DEPTH)


## true, wenn die Strecke von [level_a] nach [level_b] der Wasserfall ist.
static func is_fall_segment(level_a: float, level_b: float) -> bool:
	return absf(level_a - level_b) > FALL_DROP


## Fluss und Index des Punktes, der dem Wasserfall am nächsten liegt; leer sonst.
static func fall_river_point(data: WorldMapData) -> Array:
	var best_river: WorldMapTypes.River = null
	var best_index := -1
	var best_dist := 1e9
	for river: WorldMapTypes.River in data.rivers:
		for i: int in range(river.points.size()):
			var point := river.points[i]
			var dist := Vector2(point.x, point.z).distance_to(data.waterfall.pos)
			if dist < best_dist:
				best_dist = dist
				best_river = river
				best_index = i
	if best_river == null or best_dist > FALL_MATCH:
		return []
	return [best_river, best_index]


## Ein Flussband: je Strecke Wasserfläche plus Uferstreifen auf beiden Seiten.
static func _add_river(river: WorldMapTypes.River, field: HeightField, plan: Plan) -> void:
	for i: int in range(river.points.size() - 1):
		var a := river.points[i]
		var b := river.points[i + 1]
		if is_fall_segment(a.y, b.y):
			continue
		_add_segment(river.width, a, b, field, plan)


## Eine Strecke des Bands: Wasser in der Mitte, je 1 m Uferstreifen außen.
static func _add_segment(
	width: float, a: Vector3, b: Vector3, field: HeightField, plan: Plan
) -> void:
	var dir := Vector2(b.x - a.x, b.z - a.z)
	if dir.length() < 0.001:
		return
	var perp := Vector3(-dir.normalized().y, 0.0, dir.normalized().x)
	var half_bank := width * 0.5
	var half_water := half_bank - BANK
	var ya := water_y(field, a.y, a.x, a.z)
	var yb := water_y(field, b.y, b.x, b.z)
	var ca := Vector3(a.x, 0.0, a.z)
	var cb := Vector3(b.x, 0.0, b.z)
	_quad(
		plan.water,
		_lift(ca - perp * half_water, ya),
		_lift(ca + perp * half_water, ya),
		_lift(cb + perp * half_water, yb),
		_lift(cb - perp * half_water, yb),
		NeonPalette.WATER
	)
	for side: float in [-1.0, 1.0]:
		_quad(
			plan.banks,
			_lift(ca + perp * half_water * side, ya + BANK_LIFT),
			_lift(ca + perp * half_bank * side, ya + BANK_LIFT),
			_lift(cb + perp * half_bank * side, yb + BANK_LIFT),
			_lift(cb + perp * half_water * side, yb + BANK_LIFT),
			NeonPalette.SAND
		)


## Ein Viereck als zwei Dreiecke in die Fläche [surface].
static func _quad(
	surface: Surface, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color
) -> void:
	_face(surface, p0, p1, p2, color)
	_face(surface, p0, p2, p3, color)


## Ein Dreieck; die Reihenfolge wird gedreht, damit die Normale nach oben zeigt.
static func _face(surface: Surface, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a)
	var points: Array = [a, b, c]
	if normal.y < 0.0:
		points = [a, c, b]
		normal = -normal
	normal = normal.normalized()
	for point: Vector3 in points:
		surface.verts.append(point)
		surface.normals.append(normal)
		surface.colors.append(color)


## Punkt (x, z) auf die Höhe [y] heben.
static func _lift(xz: Vector3, y: float) -> Vector3:
	return Vector3(xz.x, y, xz.z)


## Ein See als flache, triangulierte Polygonfläche auf Pegelhöhe.
static func _add_lake(lake: WorldMapTypes.Lake, plan: Plan) -> void:
	var indices := Geometry2D.triangulate_polygon(lake.polygon)
	if indices.is_empty():
		return
	var surface := plan.toxic if lake.toxic else plan.lakes
	var color := NeonPalette.WATER_TOXIC if lake.toxic else NeonPalette.WATER
	var y := lake.level - HeightField.DATUM + LAKE_LIFT
	for index: int in indices:
		var p := lake.polygon[index]
		surface.verts.append(Vector3(p.x, y, p.y))
		surface.normals.append(Vector3.UP)
		surface.colors.append(color)


## Der Schleierfall: senkrechte Leuchtfläche von der Ober- bis zur Unterkante,
## quer zur Fließrichtung, plus Gischt-Kisten am Fuß.
static func _add_fall(data: WorldMapData, field: HeightField, plan: Plan) -> void:
	var fall := data.waterfall
	var width := DEFAULT_FALL_WIDTH
	var flow := Vector2(1.0, 0.0)
	var level := fall.top
	var ctx: Array = fall_river_point(data)
	if not ctx.is_empty():
		var river: WorldMapTypes.River = ctx[0]
		var i: int = ctx[1]
		width = river.width
		level = river.points[i].y
		var next := river.points[mini(i + 1, river.points.size() - 1)]
		var dir := Vector2(next.x, next.z) - Vector2(river.points[i].x, river.points[i].z)
		if dir.length() > 0.001:
			flow = dir.normalized()
	var perp := Vector3(-flow.y, 0.0, flow.x)
	var half := width * 0.5
	var top_y := maxf(fall.top - HeightField.DATUM, water_y(field, level, fall.pos.x, fall.pos.y))
	var bottom_y := fall.bottom - HeightField.DATUM
	var a := Vector3(fall.pos.x, 0.0, fall.pos.y) - perp * half
	var b := Vector3(fall.pos.x, 0.0, fall.pos.y) + perp * half
	_face(plan.fall, _lift(a, top_y), _lift(b, top_y), _lift(b, bottom_y), NeonPalette.WATER_FALL)
	_face(
		plan.fall, _lift(a, top_y), _lift(b, bottom_y), _lift(a, bottom_y), NeonPalette.WATER_FALL
	)
	_face(plan.fall, _lift(b, top_y), _lift(a, top_y), _lift(a, bottom_y), NeonPalette.WATER_FALL)
	_face(
		plan.fall, _lift(b, top_y), _lift(a, bottom_y), _lift(b, bottom_y), NeonPalette.WATER_FALL
	)
	plan.foam = foam_boxes(fall, width, flow)


## Gischt-Kisten am Fuß des Falls; mit festem Seed reproduzierbar.
static func foam_boxes(fall: WorldMapTypes.Waterfall, width: float, flow: Vector2) -> Array[AABB]:
	var rng := RandomNumberGenerator.new()
	rng.seed = FOAM_SEED
	var boxes: Array[AABB] = []
	var base := Vector3(fall.pos.x, fall.bottom - HeightField.DATUM, fall.pos.y)
	for i: int in range(FOAM_COUNT):
		var across := rng.randf_range(-width * 0.5, width * 0.5)
		var down := rng.randf_range(-2.0, FOAM_SPREAD)
		var offset := Vector3(-flow.y, 0.0, flow.x) * across + Vector3(flow.x, 0.0, flow.y) * down
		var size := Vector3(
			rng.randf_range(0.5, 1.6), rng.randf_range(0.3, 0.7), rng.randf_range(0.5, 1.6)
		)
		var center := base + offset + Vector3(0.0, size.y * 0.5 + rng.randf_range(0.0, 0.2), 0.0)
		boxes.append(PropInstancer.box_centered(center, size))
	return boxes


## Prüfpunkte auf allen Gewässern als Vector3(x, pegel, z): Flüsse ohne die
## Fallstrecken, Seen nur innen mit Uferabstand. Mindestens 200 Punkte.
static func sample_points(data: WorldMapData) -> Array[Vector3]:
	var samples: Array[Vector3] = river_samples(data)
	samples.append_array(lake_samples(data))
	return samples


## Prüfpunkte auf allen Flüssen, außer auf den Fallstrecken.
static func river_samples(data: WorldMapData) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	for river: WorldMapTypes.River in data.rivers:
		for i: int in range(river.points.size() - 1):
			var a := river.points[i]
			var b := river.points[i + 1]
			if is_fall_segment(a.y, b.y):
				continue
			_samples_on_segment(a, b, samples)
	return samples


## Prüfpunkte in allen Seen, nur innen mit Uferabstand LAKE_INSET.
static func lake_samples(data: WorldMapData) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	for lake: WorldMapTypes.Lake in data.lakes:
		_samples_in_lake(lake, samples)
	return samples


## Punkte alle SAMPLE_STEP auf der Strecke von [a] nach [b] (Pegel linear).
static func _samples_on_segment(a: Vector3, b: Vector3, samples: Array[Vector3]) -> void:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var steps := maxi(int(length / SAMPLE_STEP), 1)
	for s: int in range(steps + 1):
		var t := float(s) / float(steps)
		samples.append(Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t))


## Punkte im See-Raster, nur wenn innen und mindestens LAKE_INSET vom Ufer weg.
static func _samples_in_lake(lake: WorldMapTypes.Lake, samples: Array[Vector3]) -> void:
	var bounds := _polygon_bounds(lake.polygon)
	var x := bounds.position.x + LAKE_STEP * 0.5
	while x < bounds.end.x:
		var z := bounds.position.y + LAKE_STEP * 0.5
		while z < bounds.end.y:
			if Geometry2D.is_point_in_polygon(Vector2(x, z), lake.polygon):
				if _edge_distance(lake.polygon, x, z) >= LAKE_INSET:
					samples.append(Vector3(x, lake.level, z))
			z += LAKE_STEP
		x += LAKE_STEP


## Kleinster Abstand des Punktes (x, z) zu den Polygonkanten.
static func _edge_distance(polygon: PackedVector2Array, x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best := 1e9
	for i: int in range(polygon.size()):
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		best = minf(best, closest.distance_to(point))
	return best


## Die Begrenzung eines Polygons.
static func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var low := polygon[0]
	var high := polygon[0]
	for point: Vector2 in polygon:
		low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
		high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
	return Rect2(low, high - low)
