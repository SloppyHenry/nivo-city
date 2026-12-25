class_name MusicRules
extends RefCounted
## Thin bridge to the music rules in Rust (`MusikNative`, native/rust/src/leben/musik.rs):
## radio stations, the own music player and the catalog. Without the library there is no
## radio; the game then plays its built-in music.

const NATIVE := &"MusikNative"
const UNAVAILABLE_TEXT := "Musik ist auf diesem Server nicht verfügbar"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## [param raw] with defaults for missing or broken fields; {} without the library.
static func sanitize(raw: Variant) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(raw if raw is Dictionary else {})
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", text))


## {musik, geaendert}: the elapsed time settled up to [param now_ms].
static func settle(music: Dictionary, now_ms: int) -> Dictionary:
	if not available():
		return {"musik": music, "geaendert": false}
	return _parse(ClassDB.class_call_static(NATIVE, &"settle", JSON.stringify(music), now_ms))


## {musik, fehler}: [param change] {aktion, …} applied at [param now_ms].
static func change(music: Dictionary, change_wish: Dictionary, now_ms: int) -> Dictionary:
	if not available():
		return {"musik": music, "fehler": UNAVAILABLE_TEXT}
	var raw: Variant = ClassDB.class_call_static(
		NATIVE, &"change", JSON.stringify(music), JSON.stringify(change_wish), now_ms
	)
	return _parse(raw)


## What PC and phone play and show: the section plus `laeuft`, `url`, `position_ms`, `rest_ms`
## and `hoerbar`; [param place] is `fahrzeug`, `wohnung`, a building key or "" ([MusicDesk]).
static func view(music: Dictionary, now_ms: int, place: String) -> Dictionary:
	if not available() or music.is_empty():
		return {}
	var text := JSON.stringify(music)
	return _parse(ClassDB.class_call_static(NATIVE, &"view", text, now_ms, place))


## What others hear from the car with build [param plan] ({titel, beginn_ms, stufe, laut}); {} =
## nothing.
static func outside(music: Dictionary, now_ms: int, plan: Dictionary) -> Dictionary:
	if not available() or music.is_empty() or plan.is_empty():
		return {}
	var texts := [JSON.stringify(music), JSON.stringify(plan)]
	return _parse(ClassDB.class_call_static(NATIVE, &"outside", texts[0], now_ms, texts[1]))


## Size of the stereo in the car with build [param plan]: 1 to 3, 0 without one.
static func stereo(plan: Dictionary) -> int:
	if not available() or plan.is_empty():
		return 0
	return int(ClassDB.class_call_static(NATIVE, &"stereo", JSON.stringify(plan)))


## Beat of track [param title] at [param pos_ms]: x = how far into the beat (0..1), y = strength.
static func beat(title: String, pos_ms: int) -> Vector2:
	if not available():
		return Vector2(1.0, 0.0)
	return ClassDB.class_call_static(NATIVE, &"beat", title, pos_ms)


## Server time (Unix ms) now, from the music state [param music] of the client; the own clock
## before the first one arrived.
static func server_ms(music: Dictionary) -> int:
	if music.has("jetzt_ms") and music.has("empfangen_ms"):
		return int(music["jetzt_ms"]) + Time.get_ticks_msec() - int(music["empfangen_ms"])
	return int(Time.get_unix_time_from_system() * 1000.0)


## Id of the station [param step] places after [param station] (wraps around).
static func station_step(station: String, step: int) -> String:
	if not available():
		return station
	return str(ClassDB.class_call_static(NATIVE, &"station_step", station, step))


## Stations and tracks with `basis_url`.
static func catalog() -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"catalog"))


static func _parse(raw: Variant) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed is Dictionary else {}
