class_name HorizonProps
extends Object
## Immer sichtbarer Horizont: ferne Skyline, Bergkamm, Fensterlichter.
## Den Boden ums Zentrum liefert das Regionsgelände ([TerrainStreamer]); der
## frühere flache Umlandboden lag als graue Platte darüber und ist entfernt.
##
## Der Chunk ist immer sichtbar, weil der Horizont die Kamera nie verlaest.
## Alle Requisiten stecken in zwei Batches und damit in zwei Draw Calls.

## Rand der lighten Bergkante: schmler als der Berg selbst.
const EDGE_MARGIN := 6.0
## Dicke der lighten Bergkante.
const EDGE_THICKNESS := 0.9
## Energie der fernen Fensterlichter.
const LIGHT_ENERGY := 2.2
## Energie der flachen Skyline- und Bergkoerper: dunkler als das Umgebungslicht.
const BODY_ENERGY := 1.0
## Halbierung einer Maßzahl.
const HALF := 0.5


## Baut den Horizont und liefert den immer sichtbaren Chunk fuer den Streamer.
static func build(parent: Node3D, config: CityConfig, rng: RandomNumberGenerator) -> ZoneChunk:
	var chunk := _horizon_chunk()
	var plan := HorizonPlanner.plan(config.half_extent, rng)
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
