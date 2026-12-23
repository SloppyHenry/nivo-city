class_name ZoneFill
extends RefCounted
## "Viertel füllen" inside zones ([MapZones]) and around no-go areas ([MapPlaces]): the zone at
## the block's centre picks the building style and the storey range ([method keys_for]), its
## density thins the result, and no house stands in a no-go area ([method trim]).
## Without a zone and no-go area everything stays as before.


## Models for filling [param poly]: [param keys] without a zone; otherwise the zone's style
## (if it names one) limited to its storeys; empty in a park zone or if no model fits.
static func keys_for(map: MapData, poly: PackedVector2Array, keys: Array[String]) -> Array[String]:
	var zone := MapZones.zone_at(map, BuildingOverrides.centroid_of(poly))
	if zone.is_empty():
		return keys
	var r := MapZones.fill_rules(zone)
	if bool(r["empty"]):
		return [] as Array[String]
	var pool := keys if str(r["style"]).is_empty() else HouseCatalog.fill_keys(str(r["style"]))
	if int(r["min"]) <= 1 and int(r["max"]) >= MapZones.MAX_FLOORS:
		return pool
	return MapZones.keys_in_floors(pool, heights(pool), int(r["min"]), int(r["max"]))


## Model heights in metres (key → height).
static func heights(keys: Array[String]) -> Dictionary:
	var out := {}
	for k: String in keys:
		out[k] = BuildingAssets.aabb(k).size.y if BuildingAssets.exists(k) else MapZones.FLOOR_M
	return out


## [param made] without houses in no-go areas, thinned to the zone's density ([param seed]).
static func trim(
	map: MapData, poly: PackedVector2Array, made: Array[Dictionary], seed: int
) -> Array[Dictionary]:
	var blocked := MapPlaces.blocked_areas(map)
	var zone := MapZones.zone_at(map, BuildingOverrides.centroid_of(poly))
	var density := 1.0 if zone.is_empty() else float(MapZones.fill_rules(zone)["density"])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out: Array[Dictionary] = []
	for e: Dictionary in made:
		var keep := rng.randf() < density
		if keep and not MapPlaces.in_any(blocked, Vector2(float(e["x"]), float(e["z"]))):
			out.append(e)
	return out


## Appends the filler's entries to the map's placed buildings, rounded to centimetres.
static func append(map: MapData, made: Array[Dictionary]) -> void:
	for e: Dictionary in made:
		var entry := {"key": str(e["key"]), "x": snappedf(float(e["x"]), 0.01)}
		entry["z"] = snappedf(float(e["z"]), 0.01)
		entry["rot"] = snappedf(float(e["rot"]), 0.01)
		map.buildings_placed.append(entry)
