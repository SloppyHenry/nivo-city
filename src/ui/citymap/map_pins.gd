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


## What to draw of [param places]: {place, px, count} within [param area], clear of
## [param taken] (rects, grows). [param to_px] maps the world to pixels.
static func layout(
	places: Array[Dictionary],
	to_px: Transform2D,
	area: Rect2,
	taken: Array[Rect2],
	badges: bool,
	only: Array = []
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var gap := GAP if badges else RADIUS_DOT * 1.5
	for kind: StringName in KINDS:
		if hidden.get(kind, false) or not only.is_empty() and not kind in only:
			continue
		for p: Dictionary in places:
			if p["kind"] != kind:
				continue
			var px: Vector2 = to_px * (p["at"] as Vector2)
			if not area.has_point(px) or _under(taken, px):
				continue
			var near := _near(out, px, gap)
			if near.is_empty():
				out.append({"place": p, "px": px, "count": 1})
			elif near["place"]["kind"] == kind:
				near["count"] += 1
	return out


## The pixels that [param pins] cover.
static func boxes(pins: Array[Dictionary], badges: bool) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var r := RADIUS + 0.5 if badges else RADIUS_DOT
	for p: Dictionary in pins:
		out.append(Rect2((p["px"] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


## The entry of [param pins] under [param mouse]; {} without one.
static func at(pins: Array[Dictionary], mouse: Vector2) -> Dictionary:
	return _near(pins, mouse, RADIUS + 1.0)


static func draw(item: CanvasItem, pins: Array[Dictionary], badges: bool, size := RADIUS) -> void:
	for p: Dictionary in pins:
		var look: Array = KINDS[p["place"]["kind"]]
		var px: Vector2 = p["px"]
		if not badges:
			item.draw_circle(px, RADIUS_DOT + 0.8, MapPalette.HALO, true, -1.0, true)
			item.draw_circle(px, RADIUS_DOT, look[1], true, -1.0, true)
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
