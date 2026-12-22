class_name HudInfo
extends RefCounted
## What the HUD shows, computed from a [ClientState] snapshot. Pure formatting, no nodes:
## every HUD style ([HudFramed]) draws the same dictionary.
##
## Keys: `shown`, `clock`, `cash`, `bank` (texts), `name`, `has_rep`, `standing`, `street`
## (ints), `shift` (job name or ""), `shift_left` ("1:05"), `shift_progress` (0..1), `goal`
## (the taken order, "" without one), `offers` (ids of the open offers), `car` (battery text,
## "" without a car), `navi` (route text), `sky` (icon of the clock: sun, moon, cloud, rain,
## snow), `date` ("Di, 10. Dez. 2030"), `day` (true by day), `place` (where the player is),
## `slots` (first [constant SLOTS] item stacks {name, count}). [HudView] adds `lamp` (unseen
## offers) and `driving` (in the own car).

## Item slots in the hotbar.
const SLOTS := 8
## The game calendar starts on this day (Unix time, noon) and moves one day per 24 game hours.
const FIRST_DAY := 1923134400
const WEEKDAYS := ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
const MONTHS := [
	"Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez."
]
const CITY := "Neontal"


## The display values for [param state]; [param now] is the client's Unix time (display only).
static func of(state: ClientState, now: int) -> Dictionary:
	if state == null or not state.welcomed:
		return {"shown": false}
	var ruf: Variant = state.life.get("ruf")
	var rep: Dictionary = ruf if ruf is Dictionary else {}
	var hours := SaveGame.clock_hours(state.clock_seconds, state.day)
	var info := {
		"shown": true,
		"clock": SaveGame.clock_text(hours),
		"date": date_text(state.clock_seconds),
		"day": is_day(hours),
		"sky": sky(hours, WeatherSettings.sample(state.clock_seconds, state.weather)),
		"place": place(state.spot),
		"slots": slots(state.life.get("inventar", [])),
		"cash": cr(state.cash),
		"bank": cr(state.bank) if state.bank != 0 else "",
		"name": state.name,
		"has_rep": not rep.is_empty(),
		"standing": int(rep.get("ansehen", 0)),
		"street": int(rep.get("strassenruf", 0)),
		"goal": goal(state.life),
		"offers": offers(state.life),
		"car": car_text(state),
		"navi": navi_text(state.navi),
	}
	info.merge(shift(state.life, now))
	return info


## True from 6:00 to 20:00 (game hours).
static func is_day(hours: float) -> bool:
	return hours >= 6.0 and hours < 20.0


## Icon of the clock: the weather (rain, snow, cloud) wins over sun or moon.
## [param weather] is a [method WeatherSettings.sample] result.
static func sky(hours: float, weather: Dictionary) -> StringName:
	if float(weather.get("schnee", 0.0)) > 0.1:
		return &"snow"
	if float(weather.get("regen", 0.0)) > 0.1:
		return &"rain"
	if float(weather.get("wolken", 0.0)) > 0.7:
		return &"cloud"
	return &"sun" if is_day(hours) else &"moon"


## "Di, 10. Dez. 2030" for the game day of [param play_seconds] (the clock starts at 21:00).
static func date_text(play_seconds: float) -> String:
	var day := int(floor((21.0 + play_seconds / 60.0) / 24.0))
	var d := Time.get_datetime_dict_from_unix_time(FIRST_DAY + day * 86400)
	return "%s, %d. %s %d" % [WEEKDAYS[d["weekday"]], d["day"], MONTHS[d["month"] - 1], d["year"]]


## Where the player is: inside a home or building, otherwise the city or the name of the own map.
static func place(spot: Dictionary) -> String:
	var where: Variant = spot.get("ort")
	if not where is Dictionary:
		return _map_name()
	if ServerPlace.is_home(where):
		return "Zuhause"
	var stock := int((where as Dictionary).get("stock", 0))
	return "Gebäude · %d. OG" % stock if stock > 0 else "Gebäude"


static func _map_name() -> String:
	if MapSource.active_dir.is_empty():
		return CITY
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	return CITY if map == null or map.map_name.is_empty() else map.map_name.left(24)


## The first [constant SLOTS] stacks of [param items] as {id, name, count}.
static func slots(items: Variant) -> Array:
	var out := []
	if not items is Array:
		return out
	for entry: Variant in (items as Array).slice(0, SLOTS):
		if entry is Dictionary:
			var id := str(entry.get("id", ""))
			var name := str(entry.get("name", id if not id.is_empty() else "?"))
			out.append({"id": id, "name": name, "count": int(entry.get("anzahl", 1))})
	return out


## "21:30 · 200 CR" for [param info].
static func clock_cash(info: Dictionary) -> String:
	if not info.get("shown", false):
		return ""
	return "%s · %s" % [info["clock"], info["cash"]]


## The running shift: `shift` (name, "" without shift), `shift_left`, `shift_progress`.
static func shift(life: Dictionary, now: int) -> Dictionary:
	var out := {"shift": "", "shift_left": "", "shift_progress": 0.0}
	var running: Variant = life.get("schicht")
	if not running is Dictionary:
		return out
	var start := int(running.get("start", 0))
	var end := int(running.get("ende", 0))
	var left := maxi(end - now, 0)
	out["shift"] = str(running.get("name", "?"))
	out["shift_left"] = "%d:%02d" % [left / 60, left % 60]
	if end > start:
		out["shift_progress"] = clampf(float(now - start) / float(end - start), 0.0, 1.0)
	return out


## The taken order ("Auftrag: …"), "" without one. Open offers are no goal: the HUD only
## blinks a lamp at the orders button ([method offers]).
static func goal(life: Dictionary) -> String:
	var taken: Variant = life.get("npc_auftrag")
	if taken is Dictionary:
		return "Auftrag: %s" % taken.get("titel", "?")
	return ""


## Ids of the open order offers.
static func offers(life: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for def: Variant in life.get("npc_angebot", []):
		if def is Dictionary:
			out.append(str(def.get("id", "")))
	return out


## Battery and range of the electric car, "" without one.
static func car_text(state: ClientState) -> String:
	var car := state.car()
	if car.is_empty():
		return ""
	var km := float(car.get("reichweite_m", 0)) / 1000.0
	var out := "Akku %d %% · %.1f km" % [car.get("akku", 0), km]
	if state.life.has("ladung"):
		out += " · lädt"
	return out


## Distance and arrival time to the navigation goal, "" without one.
static func navi_text(navi: Dictionary) -> String:
	if not navi.has("punkte"):
		return ""
	var target: Dictionary = navi.get("ziel", {})
	var name := str(target.get("name", "Ziel"))
	var out := "→ %s %.1f km" % [name, float(navi.get("meter", 0)) / 1000.0]
	if navi.has("sekunden"):
		out += " · %d min" % maxi(1, int(ceil(float(navi["sekunden"]) / 60.0)))
	return out


## Currency with thousands grouping ("1.120 Gelt" in German, "1,120 CR" in English).
static func cr(amount: int) -> String:
	return UiFormat.money(amount)
