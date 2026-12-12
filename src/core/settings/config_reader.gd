class_name ConfigReader
extends RefCounted
## Type-safe reading from a ConfigFile. A wrong type or disallowed value gives the fallback.


## Reads a number (int is accepted and converted to float).
static func read_float(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return fallback


## Reads an integer.
static func read_int(cfg: ConfigFile, section: String, key: String, fallback: int) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_INT:
		return value
	return fallback


## Reads a boolean.
static func read_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_BOOL:
		return value
	return fallback


## Reads an integer that must be contained in [param allowed] (enums, value lists).
static func read_enum(
	cfg: ConfigFile, section: String, key: String, fallback: int, allowed: Array
) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_INT and allowed.has(value):
		return value
	return fallback


## Reads a Vector2i that must be contained in [param allowed].
static func read_vector2i(
	cfg: ConfigFile, section: String, key: String, fallback: Vector2i, allowed: Array
) -> Vector2i:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_VECTOR2I and allowed.has(value):
		return value
	return fallback


## Reads a string; if [param allowed] is non-empty, the value must be in it.
static func read_string(
	cfg: ConfigFile,
	section: String,
	key: String,
	fallback: String,
	allowed: PackedStringArray = PackedStringArray()
) -> String:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_STRING:
		var text: String = value
		if allowed.is_empty() or allowed.has(text):
			return text
	return fallback
