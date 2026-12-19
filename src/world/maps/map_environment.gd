class_name MapEnvironment
extends RefCounted
## Time of day and weather a map brings along (key `umgebung`, feature `umgebung`, see
## `docs/tech/MAP_FORMAT.md`). Map data, not a setting: a new game and a new server world start
## with it; the admin service's weather settings may override it later. Pure data.

const KEY := "umgebung"
## The game always looks like night; the clock only offers the hours the HUD shows as night
## ([method HudInfo.of]: day is 6:00 to 20:00).
const NIGHT_HOURS: Array[int] = [20, 21, 22, 23, 0, 1, 2, 3, 4, 5]
## Clock speeds: 0 = time stands still, 1 = one game hour per minute (as before).
const SPEEDS: Array[float] = [0.0, 0.5, 1.0, 2.0]
const SPEED_NAMES: Array[String] = ["Steht", "Halb so schnell", "Normal", "Doppelt"]
## Weather preset: changing with the season, or one fixed situation.
const AUTO := "wechselnd"
## Start of the game clock before maps could choose it.
const START_HOUR := 21.0


## The values of a map without `umgebung`: what every game did so far.
static func defaults() -> Dictionary:
	return {"uhrzeit": START_HOUR, "tempo": 1.0, "wetter": AUTO, "jahreszeit": "winter"}


## German error texts for a raw `umgebung` value; [] if fine or absent.
static func check(raw: Variant) -> Array[String]:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["umgebung: kein Wörterbuch"]
	var d: Dictionary = raw
	var err: Array[String] = []
	var hour: Variant = d.get("uhrzeit", START_HOUR)
	if not (hour is float or hour is int) or not int(hour) in NIGHT_HOURS:
		err.append("umgebung.uhrzeit: nur volle Nachtstunden (20 bis 5 Uhr)")
	var speed: Variant = d.get("tempo", 1.0)
	if not (speed is float or speed is int) or not float(speed) in SPEEDS:
		err.append("umgebung.tempo: nur 0, 0.5, 1 oder 2")
	var weather: Variant = d.get("wetter", AUTO)
	if not weather is String or not (weather == AUTO or weather in WeatherSettings.SITUATIONS):
		err.append("umgebung.wetter: unbekannte Wetterlage")
	var season: Variant = d.get("jahreszeit", "winter")
	if not season is String or not season in WeatherSettings.SEASONS:
		err.append("umgebung.jahreszeit: unbekannte Jahreszeit")
	return err


## Errors of the optional keys `umgebung` and `rand` of map dictionary [param d] ([MapValidator]).
static func check_map(d: Dictionary) -> Array[String]:
	return check(d.get(KEY)) + MapEdge.check(d.get(MapEdge.KEY))


## Complete values from [param raw]; missing or wrong entries keep [method defaults].
static func sanitize(raw: Variant) -> Dictionary:
	var out := defaults()
	if not raw is Dictionary:
		return out
	for key: String in out:
		var one := {key: (raw as Dictionary).get(key)}
		if (raw as Dictionary).has(key) and check(one).is_empty():
			out[key] = (raw as Dictionary)[key]
	out["uhrzeit"] = float(out["uhrzeit"])
	out["tempo"] = float(out["tempo"])
	if str(out["wetter"]).begins_with("schnee") and out["jahreszeit"] != "winter":
		out["wetter"] = AUTO  # snow only falls in winter
	return out


## true if [param d] changes nothing compared to a map without `umgebung`.
static func is_default(d: Dictionary) -> bool:
	return d.is_empty() or sanitize(d) == defaults()


## Day rule of the game clock (`uhr.tag`): {start, tempo}; {} = as before (21:00, normal).
static func day_rule(env: Dictionary) -> Dictionary:
	var e := sanitize(env)
	if is_equal_approx(float(e["uhrzeit"]), START_HOUR) and is_equal_approx(e["tempo"], 1.0):
		return {}
	return {"start": e["uhrzeit"], "tempo": e["tempo"]}


## Weather settings (`uhr.wetter`) of [param env]: its season, and a fixed situation as a
## manual situation from the start that never ends.
static func weather(env: Dictionary) -> Dictionary:
	var e := sanitize(env)
	var raw := WeatherSettings.preset()
	raw["jahreszeit"] = e["jahreszeit"]
	if e["wetter"] != AUTO:
		raw["manuell"] = {"lage": e["wetter"], "ab": 0.0, "bis": -1.0}
	return WeatherSettings.sanitize(raw)


## Hours of day from game seconds under [param rule] (`uhr.tag`, {} = 21:00, normal speed).
static func hours(seconds: float, rule: Dictionary = {}) -> float:
	var start := float(rule.get("start", START_HOUR))
	var speed := float(rule.get("tempo", 1.0))
	return fposmod(start + seconds * speed / 60.0, 24.0)


## The checked day rule from a raw `uhr.tag`; {} if absent or wrong.
static func sanitize_rule(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var probe := {"uhrzeit": d.get("start"), "tempo": d.get("tempo")}
	if not check(probe).is_empty():
		return {}
	return {"start": float(d["start"]), "tempo": float(d["tempo"])}
