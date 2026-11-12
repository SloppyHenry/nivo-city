class_name ConfigReader
extends RefCounted
## Typsicheres Lesen aus einer ConfigFile. Falscher Typ oder unerlaubter Wert ergibt den Fallback.


## Liest eine Zahl (int wird akzeptiert und in float umgewandelt).
static func read_float(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return fallback


## Liest eine Ganzzahl.
static func read_int(cfg: ConfigFile, section: String, key: String, fallback: int) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_INT:
		return value
	return fallback


## Liest einen Wahrheitswert.
static func read_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_BOOL:
		return value
	return fallback


## Liest eine Ganzzahl, die in [param allowed] enthalten sein muss (Enums, Wertelisten).
static func read_enum(
	cfg: ConfigFile, section: String, key: String, fallback: int, allowed: Array
) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_INT and allowed.has(value):
		return value
	return fallback


## Liest einen Vector2i, der in [param allowed] enthalten sein muss.
static func read_vector2i(
	cfg: ConfigFile, section: String, key: String, fallback: Vector2i, allowed: Array
) -> Vector2i:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_VECTOR2I and allowed.has(value):
		return value
	return fallback
