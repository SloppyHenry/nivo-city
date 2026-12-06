class_name JsonKinds
extends RefCounted
## Checks values against the field kinds of [GameMessage].

const NATIVE := &"JsonCheckNative"

## Can be switched off for comparison in tests.
static var native := true
static var _available := ClassDB.class_exists(NATIVE)


static func fits(value: Variant, kind: GameMessage.Kind) -> bool:
	match kind:
		GameMessage.Kind.TEXT:
			return value is String
		GameMessage.Kind.WHOLE:
			return (
				_is_number(value)
				and absf(float(value)) <= GameMessage.MAX_WHOLE
				and _is_whole(value)
			)
		GameMessage.Kind.NUMBER:
			return _is_number(value)
		GameMessage.Kind.LIST:
			return value is Array and _check(value)
		_:
			return value is Dictionary and _check(value)


## [method _is_json] in Rust ([code]JsonCheckNative[/code]), otherwise in GDScript.
static func _check(value: Variant) -> bool:
	if native and _available:
		return ClassDB.class_call_static(NATIVE, &"is_json", value, GameMessage.MAX_DEPTH)
	return _is_json(value, 0)


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _is_whole(value: Variant) -> bool:
	return value is int or floorf(float(value)) == float(value)


## Only null, bool, finite number, string, array and dictionary with string keys.
static func _is_json(value: Variant, depth: int) -> bool:
	if depth > GameMessage.MAX_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			# Loops instead of all() with a lambda: the server checks every broadcast.
			for item: Variant in value as Array:
				if not _is_json(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			var map: Dictionary = value
			for k: Variant in map:
				if not k is String or not _is_json(map[k], depth + 1):
					return false
			return true
		_:
			return false
