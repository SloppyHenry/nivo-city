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
	"slums/marktstand",
	"wahrzeichen/bahnsteige",
	"werkviertel/gasometer",
	"werkviertel/schornstein",
	"werkviertel/silos",
	"werkviertel/umspannwerk",
]

## Houses no list of the planner knows: they only stand where a map puts them.
const BY_MAP: PackedStringArray = [
	"arbeit/windkraftanlage",
	"fahrgeschaefte/mondrad",
	"fahrgeschaefte/mondrad_uferplatz",
	"flughafen/xxl_cargo_logistics_hub",
	"flughafen/xxl_concourse_gates",
	"flughafen/xxl_control_tower_hq",
	"flughafen/xxl_maintenance_hangar",
	"flughafen/xxl_terminal_main",
	"hafen/harbor_cruise_pier",
	"hafen/harbor_ferry_terminal",
	"hafen/harbor_lighthouse",
	"hafen/harbor_marina",
	"kraftwerk/kw_einlauf",
	"kraftwerk/kw_halle",
	"kraftwerk/kw_kontrolle",
	"kraftwerk/kw_kuehlturm",
	"kraftwerk/kw_reaktor",
	"kraftwerk/kw_wachturm",
	"kraftwerk/kw_werkstor",
	"laeden/apotheke",
	"laeden/blumenladen",
	"laeden/drogerie",
	"laeden/fischladen",
	"laeden/kaeseladen",
	"laeden/metzgerei",
	"laeden/obstladen",
	"laeden/sportladen",
	"laeden/tierbedarf",
	"laeden/weinhandlung",
	"ruine/ruine_einlauf",
	"ruine/ruine_halle",
	"ruine/ruine_kontrolle",
	"ruine/ruine_kuehlturm_1",
	"ruine/ruine_kuehlturm_2",
	"ruine/ruine_reaktor",
	"ruine/ruine_wachturm",
	"ruine/ruine_werkstor",
	"stadtbauten/buero_flach",
	"stadtbauten/tankstelle",
	"wachen/bld_feuerwehr",
	"wachen/bld_klinik",
	"wachen/bld_polizei",
	"wachen/bld_rettungswache",
	"wachen/xxl_airfield_fire_station",
	"wachen/harbor_water_rescue",
	"wahrzeichen/sternwarte",
	"chinatown/pagodenhaus",
	"chinatown/teehaus",
	"koreatown/pc_bang",
	"vergnuegen/cocktailbar",
	"vergnuegen/karaoke",
	"bonn_villen/villa_backstein",
	"villen/villa_artdeco",
	"villen/villa_backstein",
	"villen/villa_modern",
]


## All house models of the city ("group/model").
static func houses() -> PackedStringArray:
	var seen := {}
	var lists: Array = CityModelLists.AREA_MODELS.values()
	lists.append_array(CityModelLists.INNER_MODELS.values())
	lists.append_array(CityModelLists.LANDMARKS.values())
	lists.append(CityModelLists.FIXED.keys())
	lists.append(CityQuarters.extra_models())
	lists.append(NightlifeModels.all())
	lists.append(BY_MAP)
	for q: Dictionary in CityQuarters.QUARTERS:
		lists.append((q.get("weights", {}) as Dictionary).keys())
	var islands: Array = []
	for m: String in IslandPlanner.all_models():
		islands.append(IslandPlanner.GROUP + "/" + m)
	lists.append(islands)
	for list: Array in lists:
		for key: String in list:
			if NOT_HOUSES.has(key) or not BuildingAssets.exists(key):
				continue
			seen[key] = true
			if HouseKind.has_home(key):
				seen[key + HouseKind.HOME_END] = true
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out
