class_name EntranceLamps
extends RefCounted
## Lamps over the entrances of a building model. The house shaders light wall, step and doorway
## from them (`entrance_light.gdshaderinc`); every instance of a stack carries their places in its
## custom data, so they cost neither a light source nor a draw call.

## No lamp.
const NONE := Color(0.0, 0.0, 0.0, 0.0)
## Kinds of entrances people walk in through.
const KINDS: PackedStringArray = ["laden", "haus", "lobby", "hotel", "wohnen", "drehtuer"]
## In front of the wall (m), as `ENTRANCE_OUT` in the shader.
const OUT := 0.5
## Lamps count for entrances at street level only (m).
const STREET := Vector2(0.0, 0.6)
## Entrances closer together than this (m) share a lamp.
const APART := 2.5

static var _places: Dictionary[String, Color] = {}


## x and z of up to two lamps in the space of model [param key]; [constant NONE] without any.
static func of(key: String) -> Color:
	if not _places.has(key):
		_places[key] = (
			NONE if BuildingBatch.is_plant(key) else places(BuildingAssets.entrances(key))
		)
	return _places[key]


static func places(entrances: Array[Dictionary]) -> Color:
	var found := PackedVector2Array()
	for e: Dictionary in entrances:
		var pos: Vector3 = e["pos"]
		if not KINDS.has(str(e["art"])) or pos.y < STREET.x or pos.y > STREET.y:
			continue
		var at := Vector2(pos.x, pos.z) + (e["dir"] as Vector2) * OUT
		var near := func(p: Vector2) -> bool: return p.distance_to(at) < APART
		if found.size() < 2 and not Array(found).any(near):
			found.append(at)
	found.resize(2)
	return Color(found[0].x, found[0].y, found[1].x, found[1].y)
