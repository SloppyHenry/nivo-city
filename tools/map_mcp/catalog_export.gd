extends RefCounted
## Catalog of the map tools outside the game (`native/map_mcp`): street classes, building
## models, plants, kinds and limits, read from the game's own tables. The map server embeds
## the result (`native/map_mcp/data/catalog.json`), so the game stays the only source;
## `test_map_mcp.gd` fails when the stored file is out of date.

const OUT := "res://native/map_mcp/data/catalog.json"


static func build() -> Dictionary:
	return {
		"version": 1,
		"street_classes": _classes(),
		"street_heights": _street_heights(),
		"segment_kinds": MapValidator.KINDS.duplicate(),
		"buildings": _buildings(),
		"plants": _plants(),
		"stops": StreetStops.KINDS.duplicate(),
		"zones": MapZones.KINDS.duplicate(),
		"zone_fill": {"styles": MapZones.DEFAULT_STYLE.duplicate(), "floor_m": MapZones.FLOOR_M},
		"places": {"points": _point_places(), "areas": MapPlaces.AREA_KINDS.duplicate()},
		"terrain":
		{
			"cell": HeightField.CELL,
			"min_height": HeightField.MIN_HEIGHT,
			"max_height": HeightField.MAX_HEIGHT,
			"sea_level": HeightField.SEA_LEVEL,
			"max_cells": TerrainCodec.MAX_CELLS,
			"margin": MapTemplates.MARGIN,
		},
		"soils": HeightField.SOIL_NAMES.duplicate(),
		"works": WaterWorks.KINDS.duplicate(),
		"options": _options(),
		"growth": _growth(),
		"furniture": _furniture(),
		"landscape": _landscape(),
		"templates": _templates(),
		"limits": _limits(),
		"check": _check(),
	}


## Map settings of the editor: time of day, weather and map border.
static func _options() -> Dictionary:
	return {
		"hours": MapEnvironment.NIGHT_HOURS.duplicate(),
		"speeds": MapEnvironment.SPEEDS.duplicate(),
		"weather": [MapEnvironment.AUTO] + Array(WeatherSettings.SITUATIONS),
		"seasons": Array(WeatherSettings.SEASONS),
		"defaults": MapEnvironment.defaults(),
		"edges": MapEdge.KINDS.slice(1),
		"edge_width": [MapEdge.MIN_WIDTH, MapEdge.WIDTH, MapEdge.MAX_WIDTH],
	}


## Growth brush: kinds in the order of the native rules, their models and the mixes.
static func _growth() -> Dictionary:
	return {
		"species": GrowthBrush.SPECIES.duplicate(true),
		"mixes": GrowthBrush.MIXES.duplicate(true),
		"seed": GrowthBrush.SEED,
		"margin": GrowthBrush.MARGIN,
	}


## Where street furniture stands on the sidewalk ([StreetFurnitureSnap]).
static func _furniture() -> Dictionary:
	return {
		"reach": StreetFurnitureSnap.REACH,
		"curb_gap": StreetFurnitureSnap.CURB_GAP,
		"min_walk": StreetFurnitureSnap.MIN_WALK,
		"back_row": StreetFurnitureSnap.BACK_ROW.duplicate(),
	}


## Findings of the map check: id, severity and German text per native kind.
static func _check() -> Dictionary:
	var kinds: Array = []
	for k: Array in MapCheckText.KINDS:
		kinds.append({"id": str(k[0]), "severity": str(k[1]), "text": k[2]})
	return {"kinds": kinds, "steep_factor": MapCheckText.STEEP_FACTOR}


static func _classes() -> Array:
	var out: Array = []
	for name: String in StreetPlanData.CLASS_NAMES:
		var i := int(StreetPlanData.CLASS_NAMES[name])
		(
			out
			. append(
				{
					"name": name,
					"index": i,
					"road_width": StreetGraph.ROAD_WIDTH[i],
					"sidewalk": StreetGraph.SIDEWALK_WIDTH[i],
					"max_grade": StreetGrades.MAX_GRADE[i],
					"min_radius": StreetRules.MIN_CURVE_RADIUS[i],
					"round": TerrainFollow.round_of(i),
					"on_foot": i == StreetGraph.Class.PEDESTRIAN,
				}
			)
		)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["index"] < b["index"])
	return out


## Height rules of the street tools ([RoadLift], [RoadCrossings]) and of rails.
static func _street_heights() -> Dictionary:
	return {
		"step": RoadLift.STEP,
		"min_offset": RoadLift.MIN_OFFSET,
		"max_offset": RoadLift.MAX_OFFSET,
		"hand_tol": RoadLift.HAND_TOL,
		"even_from": RoadLift.EVEN_FROM,
		"min_gap": StreetKind.MIN_GAP,
		"track_grade": TerrainFollow.TRACK_GRADE,
		"track_round": TerrainFollow.ROUND_TRACK,
		"track_half": TerrainFollowNative.TRACK_HALF,
	}


## Models of [NightlifeModels] and the rides are listed apart (`by_hand`): what fills streets and
## zones draws from `cities`, and they need a terrace, a corner, the bank or a lot of room.
static func _buildings() -> Dictionary:
	var cities := {}
	var models := {}
	var by_hand := NightlifeModels.AREAS.duplicate(true)
	by_hand["RIDES"] = RideModel.plans().keys()
	for area: String in by_hand:
		for k: String in by_hand[area]:
			models[k] = _model(k)
	for city: String in HouseCatalog.cities():
		var tabs := {}
		for tab: String in HouseCatalog.tabs_in(city):
			var keys: Array[String] = HouseCatalog.keys_in(city, tab)
			keys = keys.filter(func(k: String) -> bool: return not HouseCatalog.by_hand(k))
			if keys.is_empty():
				continue
			keys.sort()
			tabs[tab] = keys
			for k: String in keys:
				models[k] = _model(k)
		cities[city] = tabs
	return {
		"home": CityCatalog.HOME,
		"cities": cities,
		"by_hand": by_hand,
		"over_lanes": models.keys().filter(HouseKind.spans_lane),
		"models": models,
	}


static func _model(key: String) -> Dictionary:
	var terrace := NightlifeModels.TERRACE_M.has(key)
	var r := NightlifeModels.lot(key) if terrace else BuildingAssets.rect(key)
	var height := 10.0
	var m := BuildingMeta.entry(key)
	if not m.is_empty():
		height = (m["aabb"] as AABB).size.y
	return {
		"rect":
		[
			snappedf(r.position.x, 0.01),
			snappedf(r.position.y, 0.01),
			snappedf(r.size.x, 0.01),
			snappedf(r.size.y, 0.01)
		],
		"height": snappedf(height, 0.01),
	}


static func _plants() -> Dictionary:
	var presets := {}
	for p: String in GreeneryGenerator.PRESETS:
		presets[p] = GreeneryGenerator.default_area(p)
	var tabs := {}
	var labels := {}
	var all := GreeneryCatalog.tabs()
	for tab: String in all:
		var keys: Array = (all[tab] as Array).duplicate()
		keys.sort()
		tabs[tab] = keys
		for k: String in keys:
			labels[k] = GreeneryCatalog.label_of(k)
	return {
		"presets": presets,
		"tabs": tabs,
		"labels": labels,
		"aliases": TreeModels.REPLACED.merged(PropModels.REPLACED),
	}


static func _point_places() -> Array:
	var out: Array = []
	for k: String in MapPlaces.KINDS:
		if not MapPlaces.AREA_KINDS.has(k):
			out.append(k)
	return out


static func _landscape() -> Dictionary:
	var sliders: Array = []
	for s: Array in LandscapeParams.SLIDERS:
		sliders.append({"key": s[0], "title": s[1], "min": s[2], "max": s[3]})
	return {
		"templates": LandscapeParams.TEMPLATES.duplicate(),
		"presets": LandscapeParams.PRESETS.duplicate(true),
		"sliders": sliders,
		"default_template": LandscapeParams.HILL_TOWN,
	}


static func _templates() -> Dictionary:
	var sizes := {}
	for k: int in MapTemplates.SIZES:
		var v: Vector2 = MapTemplates.SIZES[k]
		sizes[str(k)] = [v.x, v.y]
	return {
		"sizes_km": sizes,
		"half_extent_max": 452.0,
		"axis_nodes": MapTemplates.AXIS_NODES,
		"generated": {"huegel": 0.5, "berge": 0.3, "taeler": 0.4},
	}


static func _limits() -> Dictionary:
	return {
		"name_pattern": MapStore.NAME_PATTERN,
		"key_pattern": MapValidator.KEY_PATTERN,
		"max_points": MapValidator.MAX_POINTS,
		"max_items": MapValidator.MAX_ITEMS,
		"max_text": MapValidator.MAX_TEXT,
		"max_nodes": MapValidator.MAX_NODES,
		"world_limit": MapData.LIMIT,
		"max_bytes": MapData.MAX_BYTES,
		"format_version": MapData.VERSION,
		"features": MapFeatures.KNOWN.duplicate(),
	}
