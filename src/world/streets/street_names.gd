class_name StreetNames
extends RefCounted
## Bilingual street names (German and English): translates missing counterparts, generates
## district- and class-appropriate pairs without duplicates, and selects the active language.

const DE_SUFFIXES: Array = [
	["straße", " Street"],
	["strasse", " Street"],
	["allee", " Avenue"],
	["boulevard", " Boulevard"],
	["chaussee", " Boulevard"],
	["gasse", " Lane"],
	["weg", " Way"],
	["pfad", " Trail"],
	["steig", " Path"],
	["platz", " Square"],
	["ring", " Ring"],
	["damm", " Causeway"],
	["ufer", " Embankment"],
	["brücke", " Bridge"],
	["bruecke", " Bridge"],
	["treppe", " Steps"],
	["autobahn", " Highway"],
	["zubringer", " Ramp"],
]

const EN_SUFFIXES: Array = [
	[" Street", "straße"],
	[" Avenue", "allee"],
	[" Boulevard", "boulevard"],
	[" Lane", "gasse"],
	[" Way", "weg"],
	[" Trail", "pfad"],
	[" Path", "steig"],
	[" Square", "platz"],
	[" Ring", "ring"],
	[" Causeway", "damm"],
	[" Embankment", "ufer"],
	[" Bridge", "brücke"],
	[" Steps", "treppe"],
	[" Highway", "autobahn"],
	[" Ramp", "zubringer"],
]

const WORD_PAIRS: Array = [
	["Bahnhof", "Station"],
	["Markt", "Market"],
	["Hafen", "Harbor"],
	["Rhein", "Rhine"],
	["Kirch", "Church"],
	["Schloss", "Palace"],
	["Burg", "Castle"],
	["Berg", "Hill"],
	["Wald", "Forest"],
	["Mühlen", "Mill"],
	["Muehlen", "Mill"],
	["Eichen", "Oak"],
	["Rosen", "Rose"],
	["Sonnen", "Sun"],
	["Stern", "Star"],
	["Industrie", "Industrial"],
	["Werk", "Factory"],
	["Brücken", "Bridge"],
	["Bruecken", "Bridge"],
	["Turm", "Tower"],
	["Stadt", "City"],
	["Altstadt", "Old Town"],
	["Neustadt", "New Town"],
	["Nord", "North"],
	["Süd", "South"],
	["Sued", "South"],
	["Ost", "East"],
	["West", "West"],
	["Ufer", "Shore"],
	["Klinik", "Clinic"],
	["Rathaus", "City Hall"],
	["Flughafen", "Airport"],
	["Park", "Park"],
	["Neon", "Neon"],
]

const DISTRICT_STEMS: Dictionary = {
	"industrie":
	[["Werk", "Factory"], ["Stahl", "Steel"], ["Kraft", "Power"], ["Schmiede", "Forge"]],
	"hafen": [["Kai", "Quay"], ["Anker", "Anchor"], ["Werft", "Shipyard"], ["Deich", "Dike"]],
	"altstadt":
	[["Dom", "Cathedral"], ["Zunft", "Guild"], ["Kloster", "Abbey"], ["Brunnen", "Fountain"]],
	"park": [["Linden", "Linden"], ["Ahorn", "Maple"], ["Birken", "Birch"], ["Wiesen", "Meadow"]],
	"flughafen":
	[["Start", "Runway"], ["Hangar", "Hangar"], ["Flug", "Flight"], ["Wolken", "Cloud"]],
}

const GENERAL_STEMS: Array = [
	["Linden", "Linden"],
	["Eichen", "Oak"],
	["Buchen", "Beech"],
	["Kastanien", "Chestnut"],
	["Rosen", "Rose"],
	["Sonnen", "Sun"],
	["Stern", "Star"],
	["Garten", "Garden"],
	["Quellen", "Spring"],
	["Tal", "Valley"],
	["Höhen", "Heights"],
	["Ufer", "Shore"],
	["Brücken", "Bridge"],
	["Turm", "Tower"],
	["Markt", "Market"],
	["Mühlen", "Mill"],
	["Korn", "Grain"],
	["Silber", "Silver"],
]


## Returns the name in the active game language (with fallback to the other language).
static func display(de: String, en: String, english: bool = MapWords.english()) -> String:
	var primary := en.strip_edges() if english else de.strip_edges()
	if not primary.is_empty():
		return primary
	return de.strip_edges() if english else en.strip_edges()


## Translates a German street name to an English counterpart.
static func to_english(de: String) -> String:
	var src := de.strip_edges()
	if src.is_empty():
		return ""
	var low := src.to_lower()
	for pair: Array in DE_SUFFIXES:
		var suf: String = pair[0]
		if low.ends_with(suf) and src.length() > suf.length():
			var stem := src.substr(0, src.length() - suf.length()).strip_edges()
			return _translate_stem(stem, true) + str(pair[1])
	return _translate_stem(src, true)


## Translates an English street name to a German counterpart.
static func to_german(en: String) -> String:
	var src := en.strip_edges()
	if src.is_empty():
		return ""
	var low := src.to_lower()
	for pair: Array in EN_SUFFIXES:
		var suf: String = pair[0]
		if low.ends_with(suf.to_lower()) and src.length() > suf.length():
			var stem := src.substr(0, src.length() - suf.length()).strip_edges()
			return _translate_stem(stem, false) + str(pair[1])
	return _translate_stem(src, false)


static func _translate_stem(stem: String, to_en: bool) -> String:
	var s := stem.trim_suffix("-").trim_suffix(" ")
	for pair: Array in WORD_PAIRS:
		var a: String = pair[0] if to_en else pair[1]
		var b: String = pair[1] if to_en else pair[0]
		if s.to_lower() == a.to_lower():
			return b
		if s.to_lower().begins_with(a.to_lower()) and s.length() > a.length():
			return b + s.substr(a.length())
	return s


## Fills missing German and English names on every road of [param plan] without duplicates.
static func fill_plan(plan: StreetPlanData, map: MapData = null) -> void:
	if plan == null:
		return
	var de_to_en := {}
	var en_to_de := {}
	var used_de := {}
	var used_en := {}
	for r: StreetPlanData.Poly in plan.roads:
		if r.cls < 0:
			continue
		var de := r.name.strip_edges()
		var en := r.name_en.strip_edges()
		if not de.is_empty():
			used_de[de.to_lower()] = true
		if not en.is_empty():
			used_en[en.to_lower()] = true
		if not de.is_empty() and not en.is_empty():
			de_to_en[de] = en
			en_to_de[en] = de
	for i: int in plan.roads.size():
		var r := plan.roads[i]
		if r.cls < 0:
			continue
		_fill_one(r, i, plan, map, de_to_en, en_to_de, used_de, used_en)


static func _fill_one(
	r: StreetPlanData.Poly,
	idx: int,
	plan: StreetPlanData,
	map: MapData,
	de_to_en: Dictionary,
	en_to_de: Dictionary,
	used_de: Dictionary,
	used_en: Dictionary
) -> void:
	var de := r.name.strip_edges()
	var en := r.name_en.strip_edges()
	if not de.is_empty() and en.is_empty():
		if de_to_en.has(de):
			r.name_en = str(de_to_en[de])
		else:
			var made := _unique(to_english(de), used_en)
			r.name_en = made
			de_to_en[de] = made
			used_en[made.to_lower()] = true
		return
	if de.is_empty() and not en.is_empty():
		if en_to_de.has(en):
			r.name = str(en_to_de[en])
		else:
			var made := _unique(to_german(en), used_de)
			r.name = made
			en_to_de[en] = made
			used_de[made.to_lower()] = true
		return
	if not de.is_empty():
		return
	var district := _district_of(r, plan, map)
	var pair := _generate_pair(r.cls, district, idx, used_de, used_en)
	r.name = pair[0]
	r.name_en = pair[1]
	used_de[pair[0].to_lower()] = true
	used_en[pair[1].to_lower()] = true


static func _unique(base: String, used: Dictionary) -> String:
	if not used.has(base.to_lower()):
		return base
	for n: int in range(2, 1000):
		var cand := "%s %d" % [base, n]
		if not used.has(cand.to_lower()):
			return cand
	return base


static func _district_of(r: StreetPlanData.Poly, plan: StreetPlanData, map: MapData) -> String:
	if r.points.is_empty():
		return ""
	var mid3 := r.points[r.points.size() / 2]
	var mid := Vector2(mid3.x, mid3.z)
	if map != null:
		var z := MapZones.district_at(map, mid)
		if not z.is_empty():
			return z.to_lower()
	for a: StreetPlanData.Area in plan.areas:
		var hit := (
			Geometry2D.is_point_in_polygon(mid, a.polygon)
			if not a.polygon.is_empty()
			else a.rect.has_point(mid)
		)
		if hit:
			return a.name.to_lower()
	return ""


static func _class_suffix(cls: int) -> Array[String]:
	match cls:
		StreetGraph.Class.HIGHWAY:
			return ["autobahn", " Highway"]
		StreetGraph.Class.RAMP:
			return ["zubringer", " Ramp"]
		StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD:
			return ["allee", " Avenue"]
		StreetGraph.Class.LANE, StreetGraph.Class.PEDESTRIAN:
			return ["gasse", " Lane"]
		StreetGraph.Class.FOOTPATH, StreetGraph.Class.GRAVEL, StreetGraph.Class.FOREST:
			return ["weg", " Path"]
		StreetGraph.Class.STAIRS:
			return ["treppe", " Steps"]
		_:
			return ["straße", " Street"]


static func _generate_pair(
	cls: int, district: String, idx: int, used_de: Dictionary, used_en: Dictionary
) -> Array[String]:
	var pool: Array = []
	for key: String in DISTRICT_STEMS:
		if district.contains(key):
			pool.append_array(DISTRICT_STEMS[key] as Array)
	pool.append_array(GENERAL_STEMS)
	var suf := _class_suffix(cls)
	var count := pool.size()
	for step: int in count:
		var stem: Array = pool[(idx + step) % count]
		var de := str(stem[0]) + suf[0]
		var en := str(stem[1]) + suf[1]
		if not used_de.has(de.to_lower()) and not used_en.has(en.to_lower()):
			return [de, en]
	for n: int in range(2, 1000):
		var stem: Array = pool[idx % count]
		var de := "%s%s %d" % [stem[0], suf[0], n]
		var en := "%s%s %d" % [stem[1], suf[1], n]
		if not used_de.has(de.to_lower()) and not used_en.has(en.to_lower()):
			return [de, en]
	return ["Straße %d" % idx, "Street %d" % idx]
