class_name MapNewPreview
extends RefCounted
## Picture of a map that does not exist yet: the template is built in memory exactly as
## "Erstellen" would build it, then drawn as shaded terrain with streets, buildings and the
## start on top. Pure image work, safe to run in a worker thread.

## Largest picture; the map keeps its proportions inside it.
const SIZE := Vector2i(320, 208)
## Least height range (m) the colours spread over, so flat land does not look like mountains.
const MIN_RANGE := 25.0
## How strongly slopes catch light or fall into shade.
const RELIEF := 2.2
const SHADE := 0.55
## Grid spacing (m) drawn on flat land.
const GRID := 100.0


## Picture and short facts for the given choice: {"image": Image, "info": String}.
static func build(kind: StringName, size_km: int, seed: int) -> Dictionary:
	var map := MapTemplates.create(kind, size_km, seed, "Vorschau")
	var field: HeightField = null
	if not map.terrain.is_empty():
		field = TerrainCodec.decode(map.terrain)
	var img := _over_terrain(MapPreview.render(map, fit(map.size)), field, map)
	return {"image": img, "info": info(map)}


## Picture size with the proportions of a map of [param m] metres.
static func fit(m: Vector2) -> Vector2i:
	var k := minf(float(SIZE.x) / m.x, float(SIZE.y) / m.y)
	return Vector2i((m * k).round())


## "2100 × 2100 m · 8 Straßen · 0 Häuser".
static func info(map: MapData) -> String:
	var parts: Array[String] = ["%d × %d m" % [roundi(map.size.x), roundi(map.size.y)]]
	parts.append("%d Straßen" % map.segments.size())
	parts.append("%d Häuser" % map.buildings_placed.size())
	return "  ·  ".join(parts)


## Shaded terrain (flat land with a 100 m grid without one) where the plain preview shows
## only the night background.
static func _over_terrain(img: Image, field: HeightField, map: MapData) -> Image:
	var out := img.duplicate() as Image
	var w := out.get_width()
	var h := out.get_height()
	var box := map.bounds
	var step := Vector2(box.size.x / float(w), box.size.y / float(h))
	var bg := NeonPalette.NIGHT_SKY
	var span := Vector2.ZERO  # lowest and highest point
	if field != null:
		var sorted := field.heights.duplicate()
		sorted.sort()
		span = Vector2(maxf(sorted[0], HeightField.SEA_LEVEL), sorted[sorted.size() - 1])
	for y: int in h:
		var z := box.position.y + (float(y) + 0.5) * step.y
		for x: int in w:
			if not out.get_pixel(x, y).is_equal_approx(bg):
				continue
			var px := box.position.x + (float(x) + 0.5) * step.x
			if field != null:
				out.set_pixel(x, y, ground(field, Vector2(px, z), step.x, span))
			else:
				out.set_pixel(x, y, flat(px, z, step))
	return out


## Flat land: dark meadow with a faint line every [constant GRID] m.
static func flat(x: float, z: float, step: Vector2) -> Color:
	var base := NeonPalette.GRASS.lightened(0.25).darkened(SHADE * 0.25)
	var on_line := fposmod(x, GRID) < step.x or fposmod(z, GRID) < step.y
	return base.lightened(0.15) if on_line else base


## Ground colour at [param p]: dark meadow in the valleys, sand on the slopes, snow light on the
## heights of [param span]; slopes to the top left are lit.
static func ground(field: HeightField, p: Vector2, d: float, span: Vector2) -> Color:
	var y := field.height_at(p.x, p.y)
	if y < HeightField.SEA_LEVEL:
		return NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.2)
	var dx := field.height_at(p.x + d, p.y) - y
	var dz := field.height_at(p.x, p.y + d) - y
	var light := clampf(0.5 + (dx + dz) / d * RELIEF, 0.0, 1.0)
	var t := clampf((y - span.x) / maxf(span.y - span.x, MIN_RANGE), 0.0, 1.0)
	var base := NeonPalette.GRASS.lightened(0.15)
	base = base.lerp(NeonPalette.WINDOW_WARM.darkened(0.45), smoothstep(0.1, 0.7, t))
	base = base.lerp(NeonPalette.SNOW.darkened(0.15), smoothstep(0.65, 1.0, t))
	return base.lightened(0.12 * light).darkened(SHADE * (1.0 - light))
