class_name HudInfo
extends RefCounted
## What the HUD shows, computed from a [ClientState] snapshot. Pure formatting, no nodes:
## every HUD style ([HudFramed]) draws the same dictionary.
##
## Keys: `shown`, `clock`, `cash`, `bank` (texts), `name`, `has_rep`, `standing`, `street`
## (ints), `shift` (job name or ""), `shift_left` ("1:05"), `shift_progress` (0..1), `goal`
## (next goal, then battery and navigation, one per line), `date` ("Di, 10. Dez. 2030"),
## `day` (true by day), `place` (where the player is), `slots` (first [constant SLOTS] item
## stacks {name, count}).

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
		"day": hours >= 6.0 and hours < 20.0,
		"place": place(state.spot),
		"slots": slots(state.life.get("inventar", [])),
		"cash": cr(state.cash),
		"bank": cr(state.bank) if state.bank != 0 else "",
		"name": state.name,
		"has_rep": not rep.is_empty(),
		"standing": int(rep.get("ansehen", 0)),
		"street": int(rep.get("strassenruf", 0)),
		"goal":
		"\n".join(
			[goal(state.life), car_text(state), navi_text(state.navi)].filter(
				func(l: String) -> bool: return not l.is_empty()
			)
		),
	}
	info.merge(shift(state.life, now))
	return info


## "Di, 10. Dez. 2030" for the game day of [param play_seconds] (the clock starts at 21:00).
static func date_text(play_seconds: float) -> String:
	var day := int(floor((21.0 + play_seconds / 60.0) / 24.0))
	var d := Time.get_datetime_dict_from_unix_time(FIRST_DAY + day * 86400)
	return "%s, %d. %s %d" % [WEEKDAYS[d["weekday"]], d["day"], MONTHS[d["month"] - 1], d["year"]]


## Where the player is: inside a home or building, otherwise the city.
static func place(spot: Dictionary) -> String:
	var where: Variant = spot.get("ort")
	if not where is Dictionary:
		return CITY
	if ServerPlace.is_home(where):
		return "Zuhause"
	var stock := int((where as Dictionary).get("stock", 0))
	return "Gebäude · %d. OG" % stock if stock > 0 else "Gebäude"


## The first [constant SLOTS] stacks of [param items] as {name, count}.
static func slots(items: Variant) -> Array:
	var out := []
	if not items is Array:
		return out
	for entry: Variant in (items as Array).slice(0, SLOTS):
		if entry is Dictionary:
			var name := str(entry.get("name", entry.get("id", "?")))
			out.append({"name": name, "count": int(entry.get("anzahl", 1))})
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


## The next goal: the taken order, otherwise a hint at open offers, otherwise "".
static func goal(life: Dictionary) -> String:
	var taken: Variant = life.get("npc_auftrag")
	if taken is Dictionary:
		return "Auftrag: %s" % taken.get("titel", "?")
	var offers: Array = life.get("npc_angebot", [])
	if offers.is_empty():
		return ""
	return "%d %s [J]" % [offers.size(), "Angebot" if offers.size() == 1 else "Angebote"]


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


## Credits with a thousands dot: 1120 -> "1.120 CR".
static func cr(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return "%s%s%s CR" % ["-" if amount < 0 else "", digits, out]
