class_name LandscapeFields
extends RefCounted
## Reiner Planer für Felder und Wiesen einer 256-m-Kachel (W3.1, Teil von
## LandscapePlanner): Hecken an Wiesenrändern, Feldstreifen in stripe_angle,
## Bewässerungsgräben und Heuballen auf Feldern — alles innerhalb der Kachel.

## Streifenabstand auf Feldern (m); Grabenabstand ein Vielfaches davon.
const STRIPE_STEP := 4.0
const DITCH_EVERY := 16


## Stil einer Streifen-/Grabenlinie: Abstand, Breite, Höhe, Anhebung.
class LineStyle:
	extends RefCounted
	var step: float
	var width: float
	var height: float
	var lift: float

	func _init(p_step: float, p_width: float, p_height: float, p_lift: float) -> void:
		step = p_step
		width = p_width
		height = p_height
		lift = p_lift


## Wiesen: Hecken entlang der Zonenränder (mit Lücken), innen auf der Wiese.
static func plan_meadows(
	plan: LandscapePlanner.Plan,
	ctx: LandscapePlanner.Ctx,
	origin: Vector2,
	rng: RandomNumberGenerator
) -> void:
	for zone: WorldMapTypes.LandUseZone in ctx.data.land_use:
		if zone.kind == &"meadow" and poly_touches(zone.polygon, origin):
			_add_hedges(plan, zone, ctx, origin, rng)


## Hecken-Boxen alle 3 m entlang des Polygonrands, soweit die Kachel reicht.
## Eine Hecke steht, wenn kurz innen am Rand eine Wiese-Zelle liegt.
static func _add_hedges(
	plan: LandscapePlanner.Plan,
	zone: WorldMapTypes.LandUseZone,
	ctx: LandscapePlanner.Ctx,
	origin: Vector2,
	rng: RandomNumberGenerator
) -> void:
	var polygon := zone.polygon
	var centroid := _poly_centroid(polygon)
	var count := polygon.size()
	for i: int in count:
		var from := polygon[i]
		var to := polygon[(i + 1) % count]
		var seg := to - from
		var len := seg.length()
		if len < 0.01:
			continue
		var dir := seg / len
		for s: int in int(len / 3.0):
			if plan.boxes.size() >= LandscapePlanner.BOX_CAP:
				return
			var p := from + dir * (float(s) * 3.0 + 1.5)
			if not in_tile(p, origin, 2.0):
				continue
			var inside := p.lerp(centroid, 0.05)
			if ctx.uses.use_at(inside.x, inside.y) != LandUseMap.Use.MEADOW:
				continue
			if rng.randf() > 0.85:
				continue
			var y := ctx.field.world_y(p.x, p.y)
			plan.boxes.append(
				_oriented_box(atan2(dir.x, dir.y), p, y + 0.55, Vector3(3.0, 1.1, 0.9))
			)
			plan.box_colors.append(NeonPalette.HEDGE)


## Felder: Streifen in stripe_angle, Gräben, Heuballen — alles in der Kachel.
static func plan_fields(
	plan: LandscapePlanner.Plan,
	ctx: LandscapePlanner.Ctx,
	origin: Vector2,
	rng: RandomNumberGenerator
) -> void:
	for zone: WorldMapTypes.LandUseZone in ctx.data.land_use:
		if zone.kind != &"field" or not poly_touches(zone.polygon, origin):
			continue
		_stripe_lines(plan, zone, ctx, origin, LineStyle.new(STRIPE_STEP, 1.4, 0.3, 0.15))
		_stripe_lines(
			plan,
			zone,
			ctx,
			origin,
			LineStyle.new(STRIPE_STEP * float(DITCH_EVERY), 0.8, 0.15, 0.06)
		)
		_add_bales(plan, zone, ctx, origin, rng)


## Die Streifen-/Grabenlinien über die Feld-Begrenzung: alle style.step m eine
## Linie senkrecht zur Streifenrichtung, jeder Inside-Lauf eine Kiste.
static func _stripe_lines(
	plan: LandscapePlanner.Plan,
	zone: WorldMapTypes.LandUseZone,
	ctx: LandscapePlanner.Ctx,
	origin: Vector2,
	style: LineStyle
) -> void:
	var dir := _stripe_dir(zone)
	var perp := Vector2(-dir.y, dir.x)
	var clip := tile_rect(origin).grow(4.0)
	var bounds := _poly_bounds(zone.polygon).intersection(clip)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var center := bounds.get_center()
	var extent := maxf(bounds.size.x, bounds.size.y) * 0.5 + 4.0
	var basis := Basis.from_euler(Vector3(0.0, atan2(dir.x, dir.y), 0.0))
	var n := int(extent * 2.0 / style.step) + 1
	for i: int in n:
		if plan.boxes.size() >= LandscapePlanner.BOX_CAP:
			return
		var off := (float(i) - float(n) * 0.5) * style.step
		var from := center + perp * off - dir * extent
		var to := center + perp * off + dir * extent
		for run: Array in _inside_runs(from, to, ctx, 2.0):
			var a: Vector2 = run[0]
			var b: Vector2 = run[1]
			var mid := (a + b) * 0.5
			if not clip.has_point(mid) or a.distance_to(b) < 2.0:
				continue
			var y := ctx.field.world_y(mid.x, mid.y) + style.lift
			plan.boxes.append(
				_oriented_box(
					atan2(dir.x, dir.y),
					mid,
					y,
					Vector3(style.width, style.height, a.distance_to(b))
				)
			)
			plan.box_colors.append(_stripe_color(i, style.width))


## Heuballen: wenige zufällige Kisten auf den Feldzellen der Kachel.
static func _add_bales(
	plan: LandscapePlanner.Plan,
	zone: WorldMapTypes.LandUseZone,
	ctx: LandscapePlanner.Ctx,
	origin: Vector2,
	rng: RandomNumberGenerator
) -> void:
	var bounds := _poly_bounds(zone.polygon).intersection(tile_rect(origin))
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var placed := 0
	for i: int in 40:
		if placed >= 6:
			return
		var p := Vector2(
			rng.randf_range(bounds.position.x, bounds.end.x),
			rng.randf_range(bounds.position.y, bounds.end.y)
		)
		if not Geometry2D.is_point_in_polygon(p, zone.polygon):
			continue
		if ctx.uses.use_at(p.x, p.y) != LandUseMap.Use.FIELD:
			continue
		if rng.randf() > 0.25:
			continue
		var y := ctx.field.world_y(p.x, p.y)
		plan.boxes.append(_oriented_box(rng.randf() * TAU, p, y + 0.6, Vector3(1.5, 1.2, 1.5)))
		plan.box_colors.append(NeonPalette.HAY)
		placed += 1


## Die Inside-Läufe der Strecke [from]→[to] im Feld (Abtastung [step] m).
## Innen heißt: Landnutzungs-Raster sagt FIELD — das kodiert die Feldpolygone
## bereits in 20-m-Zellen und ist um Größenordnungen schneller als eine
## Punkt-in-Polygon-Prüfung auf jedem Abtastpunkt.
static func _inside_runs(
	from: Vector2, to: Vector2, ctx: LandscapePlanner.Ctx, step: float
) -> Array:
	var runs: Array = []
	var n := maxi(int(from.distance_to(to) / step), 1)
	var run_start := Vector2.ZERO
	var in_run := false
	for s: int in n + 1:
		var p := from.lerp(to, float(s) / float(n))
		var inside := ctx.uses.use_at(p.x, p.y) == LandUseMap.Use.FIELD
		if inside and not in_run:
			run_start = p
			in_run = true
		elif not inside and in_run:
			runs.append([run_start, p])
			in_run = false
	if in_run:
		runs.append([run_start, to])
	return runs


## Gedrehte Einheitswürfel-Kiste um [p] mit Grundhöhe [y] und Größe [size].
static func _oriented_box(yaw: float, p: Vector2, y: float, size: Vector3) -> Transform3D:
	return Transform3D(
		Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled_local(size), Vector3(p.x, y, p.y)
	)


## Streifenrichtung der Zone aus stripe_angle (Grad, gegen die x-Achse).
static func _stripe_dir(zone: WorldMapTypes.LandUseZone) -> Vector2:
	var angle := deg_to_rad(zone.stripe_angle)
	return Vector2(cos(angle), sin(angle))


## Streifenfarbe im Wechsel; Gräben (schmal) bekommen die Wasserfarbe.
static func _stripe_color(i: int, width: float) -> Color:
	if width < 1.0:
		return NeonPalette.WATER_EDGE
	return NeonPalette.FIELD_HIGH if i % 2 == 0 else NeonPalette.FIELD_ROW


## Das Kachel-Rechteck zu [origin].
static func tile_rect(origin: Vector2) -> Rect2:
	return Rect2(origin, Vector2(LandscapePlanner.TILE, LandscapePlanner.TILE))


## Liegt [p] im um [grow] erweiterten Kachel-Rechteck?
static func in_tile(p: Vector2, origin: Vector2, grow: float) -> bool:
	return tile_rect(origin).grow(grow).has_point(p)


## Berührt das Polygon die Kachel überhaupt?
static func poly_touches(polygon: PackedVector2Array, origin: Vector2) -> bool:
	return _poly_bounds(polygon).grow(4.0).intersects(tile_rect(origin))


## Die Begrenzung eines Polygons.
static func _poly_bounds(polygon: PackedVector2Array) -> Rect2:
	var low := polygon[0]
	var high := low
	for point: Vector2 in polygon:
		low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
		high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
	return Rect2(low, high - low)


## Der Flächenschwerpunkt eines Polygons (Richtung "innen" am Rand).
static func _poly_centroid(polygon: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for point: Vector2 in polygon:
		sum += point
	return sum / float(polygon.size())
