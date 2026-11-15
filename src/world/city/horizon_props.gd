class_name HorizonProps
extends Object
## Immer sichtbarer Horizont: Umlandboden, ferne Skyline, Bergkamm, Fensterlichter.
##
## Der Chunk ist immer sichtbar, weil der Horizont die Kamera nie verlaest.
## Alle Requisiten stecken in drei Batches und damit in drei Draw Calls.

## Breite des Umlandbodens um das Zentrum herum.
const TERRAIN_SPAN := 1400.0
## Dicke des Umlandbodens unterhalb der Stadtflche.
const TERRAIN_SINK := 1.2
## Oberkante des Umlandbodens: knapp unter der Stadtflche.
const TERRAIN_TOP := 0.02
## Rand der lighten Bergkante: schmler als der Berg selbst.
const EDGE_MARGIN := 6.0
## Dicke der lighten Bergkante.
const EDGE_THICKNESS := 0.9
## Energie der fernen Fensterlichter.
const LIGHT_ENERGY := 2.2
## Energie der flachen Skyline- und Bergkoerper: dunkler als das Umgebungslicht.
const BODY_ENERGY := 1.0
## Rauheit des Umlandbodens.
const TERRAIN_ROUGHNESS := 0.95
## Halbierung einer Maßzahl.
const HALF := 0.5


## Baut den Horizont und liefert den immer sichtbaren Chunk fuer den Streamer.
static func build(parent: Node3D, config: CityConfig, rng: RandomNumberGenerator) -> ZoneChunk:
	var chunk := _horizon_chunk()
	var plan := HorizonPlanner.plan(config.half_extent, rng)
	_add_batch(chunk, _terrain_batch(config.half_extent))
	_add_batch(chunk, _bodies_batch(plan.towers, plan.ridges))
	_add_batch(chunk, _lights_batch(plan.lights))
	parent.add_child(chunk)
	return chunk


## Batch ohne Schattenwurf: der Horizont wirft nie, das spart Draw Calls.
static func _add_batch(chunk: ZoneChunk, batch: MultiMeshInstance3D) -> void:
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(batch)


## ein immer sichtbarer Chunk ohne Fachindizes: der Streamer blendet ihn nie aus.
static func _horizon_chunk() -> ZoneChunk:
	var chunk := ZoneChunk.new()
	chunk.name = "Horizon"
	chunk.zone = ZoneMap.Zone.RURAL
	chunk.always_visible = true
	return chunk


## Umlandboden: vier Randbahnen rund um die Karte, Fluss und Stadt bleiben frei.
static func _terrain_batch(half_extent: float) -> MultiMeshInstance3D:
	var data := PropInstancer.BoxData.new()
	for rect: Rect2 in _strip_rects(half_extent):
		data.append(_box(rect), NeonPalette.HILL)
	return PropInstancer.box_batch(
		"HorizonGround", data, _plain(NeonPalette.HILL, TERRAIN_ROUGHNESS)
	)


## Randbahnen rund um die Karte: Nord, Sud, Ost und West bis in den Horizont.
static func _strip_rects(half_extent: float) -> Array[Rect2]:
	var wide := TERRAIN_SPAN * 2.0
	var depth := TERRAIN_SPAN - half_extent
	return [
		Rect2(Vector2(-half_extent, half_extent), Vector2(wide, depth)),
		Rect2(Vector2(-half_extent, -TERRAIN_SPAN), Vector2(wide, depth)),
		Rect2(Vector2(half_extent, -half_extent), Vector2(depth, wide)),
		Rect2(Vector2(-TERRAIN_SPAN, -half_extent), Vector2(depth, wide)),
	]


## Kasten ueber einer Randbahn: die Oberkante bleibt unter der Stadtflche.
static func _box(rect: Rect2) -> AABB:
	var size := Vector3(rect.size.x, TERRAIN_SINK + TERRAIN_TOP, rect.size.y)
	return AABB(Vector3(rect.position.x, -TERRAIN_SINK, rect.position.y), size)


## Koerper der fernen Skyline und der Bergkamme samt lighter Bergkante.
## Die flache Glow-Rinde ohne Blinken macht die Koerper zu dunklen Umrissen.
static func _bodies_batch(
	towers: Array[HorizonPlanner.Place], ridges: Array[HorizonPlanner.Place]
) -> MultiMeshInstance3D:
	var data := PropInstancer.BoxData.new()
	for tower: HorizonPlanner.Place in towers:
		data.append(_slab(tower), NeonPalette.SKYLINE)
	for ridge: HorizonPlanner.Place in ridges:
		data.append(_slab(ridge), NeonPalette.HILL)
		data.append(_edge(ridge), NeonPalette.HILL_EDGE)
	return PropInstancer.box_batch("HorizonBodies", data, PropInstancer.glow_material(BODY_ENERGY))


## Kasten ueber dem Umlandboden: die Unterkante liegt auf Hoehe 0.
static func _slab(place: HorizonPlanner.Place) -> AABB:
	var center := place.position + Vector3(0.0, place.size.y * HALF, 0.0)
	return PropInstancer.box_centered(center, place.size)


## lighte Kante auf der Oberseite eines Berges: schmler als der Berg.
static func _edge(place: HorizonPlanner.Place) -> AABB:
	var size := Vector3(place.size.x - EDGE_MARGIN, EDGE_THICKNESS, place.size.z - EDGE_MARGIN)
	var center := place.position + Vector3(0.0, place.size.y - EDGE_THICKNESS * HALF, 0.0)
	return PropInstancer.box_centered(center, size)


## Glow-Batch der fernen Fensterlichter.
static func _lights_batch(lights: Array[HorizonPlanner.Place]) -> MultiMeshInstance3D:
	var data := PropInstancer.BoxData.new()
	for light: HorizonPlanner.Place in lights:
		var box := PropInstancer.box_centered(light.position, light.size)
		data.append(box, NeonPalette.WINDOW_WARM)
	return PropInstancer.box_batch("HorizonLights", data, PropInstancer.glow_material(LIGHT_ENERGY))


## Stumpfes Material mit Instanzfarben.
static func _plain(color: Color, roughness: float) -> StandardMaterial3D:
	return PropInstancer.plain_material(color, roughness)
