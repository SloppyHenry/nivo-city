class_name StoreRules
extends RefCounted
## Thin bridge to the shops one walks through in Rust (`EinkaufNative`,
## native/rust/src/einkauf): sales rooms, floor plans and where the goods stand. Lengths are in
## the frame of the house model, angles in degrees as in Blender (0 = facing −Z).

const NATIVE := &"EinkaufNative"
## `form` of kinds without a walk through the shop.
const COUNTER_FORMS: PackedStringArray = ["karte", "friseur"]

static var _rooms: Dictionary = {}


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Houses with a sales room {model: {raum: [x0, z0, x1, z1], boden, tuer: [x, z, width], ganz}}.
static func rooms() -> Dictionary:
	if _rooms.is_empty() and available():
		_rooms = _json(ClassDB.class_call_static(NATIVE, &"rooms"))
	return _rooms


## Whether one shops by walking through a shop of [param kind] in the house [param model].
static func walkable(model: String, kind: Dictionary) -> bool:
	return rooms().has(model) and not str(kind.get("form", "karte")) in COUNTER_FORMS


## Floor plan of a shop of kind [param kind_id] in [param model] (`plan.rs`, plus `masse` of
## its goods); {} if one cannot walk through it.
static func plan(model: String, kind_id: String) -> Dictionary:
	if not available():
		return {}
	return _json(ClassDB.class_call_static(NATIVE, &"plan", model, kind_id))


## All pieces of the plan: x, y, z and degrees each, compartment by compartment. The last one
## of a compartment is taken first.
static func pieces(model: String, kind_id: String) -> PackedFloat32Array:
	if not available():
		return PackedFloat32Array()
	return ClassDB.class_call_static(NATIVE, &"pieces", model, kind_id)


## Size and shape {form, b, t, h} of the ware [param id]; {} if no shop has it.
static func size(id: String) -> Dictionary:
	return _json(ClassDB.class_call_static(NATIVE, &"size", id)) if available() else {}


## The profile [param avatar] in the clothes [param wares] of a shop of kind [param kind_id]
## (nothing is bought); {} if they cannot be put on.
static func try_on(kind_id: String, avatar: Dictionary, wares: PackedStringArray) -> Dictionary:
	if not available():
		return {}
	var full := JSON.stringify(AvatarProfile.config(avatar).to_dict())
	return _json(ClassDB.class_call_static(NATIVE, &"try_on", kind_id, full, wares))


## The live shops of a server; null without the library.
static func create() -> Object:
	return ClassDB.instantiate(NATIVE) if available() else null


## The shop door of [param model] in its own frame {pos, dir (out, xz), width}; {} without one.
static func door(model: String) -> Dictionary:
	var room: Dictionary = rooms().get(model, {})
	if room.is_empty():
		return {}
	var at: Array = room["tuer"]
	var pos := Vector3(float(at[0]), float(room["boden"]), float(at[1]))
	return {"pos": pos, "dir": Vector2(0, -1), "width": float(at[2])}


static func _json(raw: Variant) -> Dictionary:
	var text := str(raw)
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}
