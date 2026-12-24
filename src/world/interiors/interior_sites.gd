class_name InteriorSites
extends RefCounted
## Which city models are houses at all (and therefore must be enterable).
## Pure data: yards, industrial plant, open stalls and street objects are not
## houses.

const NOT_HOUSES: PackedStringArray = [
	"freizeit/autokino",
	"hinterhoefe/hof",
	"hinterhoefe/werkhof",
	"industrie/chemiewerk",
	"industrie/containerstapel",
	"industrie/kuehlturm",
	"industrie/lkw_umschlag",
	"industrie/portalkran",
	"industrie/schrottplatz",
	"industrie/tanklager",
	"industrie/werkstor",
	"nachtleben/strandbar",
	"slums/marktstand",
	"wahrzeichen/bahnsteige",
	"werkviertel/gasometer",
	"werkviertel/schornstein",
	"werkviertel/silos",
	"werkviertel/umspannwerk",
]


## All house models the city planner can place ("group/model").
static func houses() -> PackedStringArray:
	var seen := {}
	var lists: Array = CityModelLists.AREA_MODELS.values()
	lists.append_array(CityModelLists.INNER_MODELS.values())
	lists.append_array(CityModelLists.LANDMARKS.values())
	lists.append(CityModelLists.FIXED.keys())
	lists.append(CityQuarters.extra_models())
	lists.append(NightlifeModels.all())
	for q: Dictionary in CityQuarters.QUARTERS:
		lists.append((q.get("weights", {}) as Dictionary).keys())
	var islands: Array = []
	for m: String in IslandPlanner.all_models():
		islands.append(IslandPlanner.GROUP + "/" + m)
	lists.append(islands)
	for list: Array in lists:
		for key: String in list:
			if not NOT_HOUSES.has(key) and BuildingAssets.exists(key):
				seen[key] = true
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out
