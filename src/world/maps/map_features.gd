class_name MapFeatures
extends RefCounted
## What a map needs from the game (`docs/tech/MAP_FORMAT.md`, "Versions and features"):
## the format version plus the list `braucht` of features. A game loads a map only if it knows
## the version and every listed feature, so an older game or server refuses the map with a
## clear message instead of showing a different world.

## Street heights stored per segment (`profil`, `profil_hand`).
const PROFILE := "profil"
## Streets built as bridge or tunnel (`bauart`).
const BUILT_KIND := "bauart"
## Rivers and lakes (`gelaende.gewaesser`).
const WATER := "gewaesser"
## Shore walls, quays, basins and dams (`gelaende.wasserbau`).
const WATER_WORKS := "wasserbau"
## Harbour basins in the city water (`gelaende.hafenbecken`).
const HARBOUR := HarbourBasins.KEY
## Zones as areas (`zonen`).
const ZONES := "zonen"
## Special places: missions, shops, parking, no-go areas (`orte`).
const PLACES := "orte"
## Boat berths among the places (`orte` with `art` `liegeplatz`): older games refuse that kind.
const BERTHS := "liegeplatz"
## Several player starts or a start with mode/name (`starts`, `spieler_start.modus`).
const STARTS := "starts"
## Time of day and weather of the map (`umgebung`, [MapEnvironment]).
const ENVIRONMENT := "umgebung"
## How the world ends at the map border (`rand`, [MapEdge]).
const EDGE := "rand"
## Subway (`ubahn`, [MapMetro]).
const METRO := "ubahn"
## A seed (`startwert`, `gebaeude.startwert`) beyond [constant MapData.LIMIT]: older games took
## it for a coordinate and refused the map without a helpful reason.
const SEED := "startwert"
## Not a map content but the state of the game: a server adds it to the needs it tells guests
## ([method for_guests]). Raise the number when older games no longer fit a server.
## 2: larger homes, traffic codec 3.
const GAME_STATE := "spielstand_2"
## Features this game understands; new content adds a name here.
const KNOWN: Array[String] = [
	PROFILE,
	BUILT_KIND,
	WATER,
	ZONES,
	PLACES,
	BERTHS,
	STARTS,
	ENVIRONMENT,
	EDGE,
	SegmentTrasse.FEATURE,
	WATER_WORKS,
	HARBOUR,
	SEED,
	GAME_STATE,
	METRO,
]
## First format version with the list `braucht`.
const FEATURE_VERSION := 3


## Features map dictionary [param d] uses, sorted.
static func used(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var profile := false
	var built := false
	var segs: Variant = d.get("segmente", [])
	for s: Variant in segs if segs is Array else []:
		if s is Dictionary:
			var p: Variant = (s as Dictionary).get("profil")
			profile = profile or (p is Array and not (p as Array).is_empty())
			built = built or (s as Dictionary).has("bauart")
	if built:
		out.append(BUILT_KIND)
	if _has_water(d.get("gelaende")):
		out.append(WATER)
	if d.get("gelaende") is Dictionary and _filled(d["gelaende"].get(HarbourBasins.KEY)):
		out.append(HARBOUR)
	if _has_berths(d.get("orte")):
		out.append(BERTHS)
	if _filled(d.get("orte")):
		out.append(PLACES)
	if profile:
		out.append(PROFILE)
	if d.get(MapEdge.KEY) is Dictionary:
		out.append(EDGE)
	if _filled(d.get("starts")) or _start_extra(d.get("spieler_start")):
		out.append(STARTS)
	if _big_seed(d) or _big_seed(d.get("gebaeude")):
		out.append(SEED)
	if SegmentTrasse.used(d):
		out.append(SegmentTrasse.FEATURE)
	if MapMetro.used(d.get(MapMetro.KEY)):
		out.append(METRO)
	if d.get(MapEnvironment.KEY) is Dictionary:
		out.append(ENVIRONMENT)
	if _has_works(d.get("gelaende")):
		out.append(WATER_WORKS)
	if _filled(d.get("zonen")):
		out.append(ZONES)
	return out


## The version a writer stores for [param d]: 3 with features, 2 with terrain, otherwise 1.
static func version_for(d: Dictionary) -> int:
	if not used(d).is_empty():
		return FEATURE_VERSION
	var t: Variant = d.get("gelaende")
	return 2 if t is Dictionary and not (t as Dictionary).is_empty() else 1


## German reason why this game can't load [param d]; "" if it can.
static func problem(d: Dictionary) -> String:
	var ver := int(d.get("version", 0))
	if ver > MapData.VERSION:
		return (
			"Die Karte hat Format %d, dieses Spiel kann nur bis %d. Bitte das Spiel aktualisieren."
			% [ver, MapData.VERSION]
		)
	var need: Variant = d.get("braucht", [])
	if not need is Array or (need as Array).size() > 64:
		return "braucht: Liste von Merkmalen erwartet"
	var unknown := missing(need as Array, KNOWN)
	if not unknown.is_empty():
		return (
			"Die Karte braucht %s; das kann dieses Spiel noch nicht. Bitte das Spiel aktualisieren."
			% ", ".join(unknown)
		)
	return ""


## What this game understands: `{version, merkmale}` (welcome, metrics, map reference).
static func capability() -> Dictionary:
	return {"version": MapData.VERSION, "merkmale": KNOWN.duplicate()}


## The needs of a loaded map for its reference: `{version, braucht}`.
static func needs_of(map: MapData) -> Dictionary:
	return {"version": map.version, "braucht": map.needs.duplicate()}


## The map reference [param karte] as guests get it: [constant GAME_STATE] is among the needs, so
## a game too old for this server refuses to join and asks for an update. The original stays.
static func for_guests(karte: Dictionary) -> Dictionary:
	if karte.is_empty():
		return karte
	var out := karte.duplicate(true)
	var fmt: Variant = out.get("format")
	var needs: Dictionary = fmt if fmt is Dictionary else {"version": 1}
	var list: Array = (needs.get("braucht", []) as Array).duplicate()
	if not GAME_STATE in list:
		list.append(GAME_STATE)
	needs["braucht"] = list
	out["format"] = needs
	return out


## German reason why this game can't show the server's map from reference [param karte]
## (`format` = [method needs_of]); "" if it can or the server doesn't say.
static func refusal(karte: Dictionary) -> String:
	var fmt: Variant = karte.get("format")
	if not fmt is Dictionary:
		return ""
	var probe := {"version": (fmt as Dictionary).get("version", 0)}
	probe["braucht"] = (fmt as Dictionary).get("braucht", [])
	var why := problem(probe)
	if why.is_empty():
		return ""
	return "Der Server spielt eine neuere Karte. " + why


## Entries of [param need] that are not strings in [param known] (texts shortened).
static func missing(need: Array, known: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for n: Variant in need:
		var name := str(n).left(40)
		if not n is String or not name in known:
			out.append(name)
	return out


static func _big_seed(v: Variant) -> bool:
	if not v is Dictionary:
		return false
	var seed_value: Variant = (v as Dictionary).get("startwert")
	return (seed_value is float or seed_value is int) and absf(float(seed_value)) > MapData.LIMIT


static func _has_water(t: Variant) -> bool:
	if not t is Dictionary:
		return false
	var w: Variant = (t as Dictionary).get("gewaesser")
	return w is Array and not (w as Array).is_empty()


static func _has_works(t: Variant) -> bool:
	if not t is Dictionary:
		return false
	var w: Variant = (t as Dictionary).get("wasserbau")
	return w is Dictionary and not (w as Dictionary).is_empty()


static func _has_berths(places: Variant) -> bool:
	for p: Variant in places if places is Array else []:
		if p is Dictionary and str((p as Dictionary).get("art", "")) == MapPlaces.BERTH:
			return true
	return false


static func _filled(v: Variant) -> bool:
	return v is Array and not (v as Array).is_empty()


static func _start_extra(v: Variant) -> bool:
	return v is Dictionary and ((v as Dictionary).has("modus") or (v as Dictionary).has("name"))
