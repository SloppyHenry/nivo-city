class_name JsonKinds
extends RefCounted
## Prüft Werte gegen die Feldarten von [GameMessage].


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
			return value is Array and _is_json(value, 0)
		_:
			return value is Dictionary and _is_json(value, 0)


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _is_whole(value: Variant) -> bool:
	return value is int or floorf(float(value)) == float(value)


## Nur null, Bool, endliche Zahl, String, Array und Dictionary mit String-Schlüsseln.
static func _is_json(value: Variant, depth: int) -> bool:
	if depth > GameMessage.MAX_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			return (value as Array).all(
				func(item: Variant) -> bool: return _is_json(item, depth + 1)
			)
		TYPE_DICTIONARY:
			var map: Dictionary = value
			return map.keys().all(
				func(k: Variant) -> bool: return k is String and _is_json(map[k], depth + 1)
			)
		_:
			return false
