class_name MapPins
extends RefCounted
## The marked places of the city maps by kind: icon, colour, the filter of the legend and the
## pins on the picture. Far away a place is a dot, close up a badge; near ones of a kind join.

## Kinds in the order of the legend: icon and colour.
const KINDS := {
	&"metro": [&"subway", NeonPalette.NEON_CYAN],
	&"laden": [&"bag", NeonPalette.WINDOW_MAGENTA],
	&"nacht": [&"moon", NeonPalette.NEON_VIOLET],
	&"saeule": [&"charge", NeonPalette.NEON_GREEN],
	&"taxi": [&"car", NeonPalette.NEON_YELLOW],
	&"bus": [&"bus_stop", NeonPalette.WINDOW_WARM],
	&"boot": [&"water", NeonPalette.WATER_SPARK],
	&"parken": [&"plate", NeonPalette.UI_TEXT],
	&"tanken": [&"road", NeonPalette.NEON_ORANGE],
	&"aussicht": [&"terrain", NeonPalette.WINDOW_WARM],
	&"automat": [&"cube", NeonPalette.UI_TEXT_DIM],
}
## Pixels per metre (1280 px screen) from which places are badges.
const BADGE_FROM := 0.75
const RADIUS := 5.6
const RADIUS_DOT := 1.7
## Badges closer than this join or give way (px).
const GAP := 13.0
const GAP_DOT := 7.0

## Kinds switched off in the legend; the same on every map until the game ends.
static var hidden: Dictionary[StringName, bool] = {&"automat": true}


## Kinds that [param data] has, in legend order.
static func kinds_of(data: CityMapData) -> Array[StringName]:
	var there := {}
	for p: Dictionary in data.places if data != null else []:
		there[p["kind"]] = true
	var out: Array[StringName] = []
	for k: StringName in KINDS:
		if there.has(k):
			out.append(k)
	return out


static func count(data: CityMapData, kind: StringName) -> int:
	return data.places.filter(func(p: Dictionary) -> bool: return p["kind"] == kind).size()


static func toggle(kind: StringName) -> void:
	hidden[kind] = not hidden.get(kind, false)


## The places of [param map] ([ShopMap]) as pins: shops, bars and clubs, vending machines.
static func shops(map: ShopMap) -> Array[Dictionary]:
	var titles := {}
	for k: Variant in ShopRules.catalog():
		if k is Dictionary:
			titles[str((k as Dictionary).get("id", ""))] = str((k as Dictionary).get("name", ""))
	var out: Array[Dictionary] = []
	for s: Dictionary in map.sites:
		var art := str(s["art"])
		var kind := &"laden"
		if art == ShopRules.VENDING:
			kind = &"automat"
		elif art in ["bar", "club"]:
			kind = &"nacht"
		var title: String = titles.get(art, MapWords.of(art).capitalize())
		out.append({"kind": kind, "name": title, "at": Vector2(float(s["x"]), float(s["z"]))})
	return out


## The places of [param places] that are switched on, near ones joined for [param scale] pixels per
## metre: {kind, place (the first), at (their middle), count, mixed}. Independent of the view, so
## that nothing jumps while the map moves.
static func groups(places: Array[Dictionary], scale: float, badges: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var same := (GAP if badges else GAP_DOT) / scale
	var other := (GAP * 0.7 if badges else RADIUS_DOT * 2.0) / scale
	for kind: StringName in KINDS:
		if hidden.get(kind, false):
			continue
		for p: Dictionary in places:
			if p["kind"] != kind:
				continue
			var into := _joins(out, p, same, other)
			if into.is_empty():
				var one := {"kind": kind, "place": p, "at": p["at"], "count": 1, "mixed": false}
				out.append(one)
				continue
			into["count"] += 1
			into["mixed"] = into["mixed"] or into["kind"] != kind
			into["at"] += ((p["at"] as Vector2) - into["at"]) / float(into["count"])
	return out


## The group [param p] belongs to: of its kind within [param same] m, else any within
## [param other] m; {} for none.
static func _joins(list: Array[Dictionary], p: Dictionary, same: float, other: float) -> Dictionary:
	var best := {}
	var d := INF
	for g: Dictionary in list:
		var own: bool = g["kind"] == p["kind"]
		var here := (g["place"]["at"] as Vector2).distance_to(p["at"])
		if here < (same if own else other) and here < d:
			d = here
			best = g
	return best


## Those of [param list] within [param area] and clear of [param taken], with their pixel "px".
static func layout(
	list: Array[Dictionary], to_px: Transform2D, area: Rect2, taken: Array[Rect2]
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in list:
		var px: Vector2 = to_px * (g["at"] as Vector2)
		if area.has_point(px) and not _under(taken, px):
			g["px"] = px
			out.append(g)
	return out


## The pixels that [param pins] cover.
static func boxes(pins: Array[Dictionary], badges: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p: Dictionary in pins:
		var r := RADIUS + 0.5 if badges else _dot(p)
		out.append(Rect2((p["px"] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


## The entry of [param pins] under [param mouse]; {} without one.
static func at(pins: Array[Dictionary], mouse: Vector2) -> Dictionary:
	return _near(pins, mouse, RADIUS + 1.0)


static func draw(item: CanvasItem, pins: Array[Dictionary], badges: bool, size := RADIUS) -> void:
	for p: Dictionary in pins:
		var look: Array = KINDS[p["kind"]]
		var px: Vector2 = p["px"]
		if not badges:
			item.draw_circle(px, _dot(p) + 0.8, MapPalette.HALO, true, -1.0, true)
			item.draw_circle(px, _dot(p), look[1], true, -1.0, true)
			continue
		MapMarks.badge(item, px, size, look[0], look[1])
		if int(p["count"]) > 1:
			var corner := px + Vector2(size, -size) * 0.8
			item.draw_circle(corner, 3.0, look[1], true, -1.0, true)
			var digits := str(p["count"])
			var left := corner - Vector2(MapMarks.width(digits, 5) * 0.5, -1.8)
			item.draw_string(
				MapMarks.face(), left, digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 5, MapPalette.HALO
			)


## Radius of a dot: a little larger for several places.
static func _dot(pin: Dictionary) -> float:
	return RADIUS_DOT + minf(0.45 * sqrt(float(pin["count"]) - 1.0), 1.5)


## Name of a joined pin: "5 × Läden", "3 × Orte" for different kinds.
static func group_title(pin: Dictionary) -> String:
	if int(pin["count"]) == 1:
		return title(pin["place"])
	var word := MapWords.of("orte" if pin["mixed"] else str(pin["kind"]))
	return "%d × %s" % [pin["count"], word]


## Title and kind of [param place]; without a name of its own only the kind.
static func title(place: Dictionary) -> String:
	var own := str(place.get("name", ""))
	return own if not own.is_empty() else MapWords.of(str(place["kind"]))


static func _near(pins: Array[Dictionary], px: Vector2, gap: float) -> Dictionary:
	var best := {}
	var d := gap
	for p: Dictionary in pins:
		var here := px.distance_to(p["px"])
		if here < d:
			d = here
			best = p
	return best


static func _under(taken: Array[Rect2], px: Vector2) -> bool:
	return taken.any(func(r: Rect2) -> bool: return r.has_point(px))
