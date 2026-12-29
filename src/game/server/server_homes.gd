class_name ServerHomes
extends RefCounted
## Primary apartments in multiplayer: which buildings of the map are homes, and where
## their front door is. The server gives every new player an apartment ([LifeRules],
## Rust `wohnen.rs`) and lets them start at its door instead of on the street.

## Model groups with apartments and how many players one building takes.
const SEATS := {
	"haeuser": 2,
	"altstadt": 6,
	"hinterhoefe": 6,
	"slums": 6,
	"hochhaeuser": 20,
	"wolkenkratzer": 30,
}
## The figure stands this far in front of the facade (m).
const DOOR_GAP := 1.5
## New players don't start among shacks or in a back yard if the map has other homes ...
const POOR_START: Array[String] = ["slums", "hinterhoefe"]
## ... and only where this much room (m) is free in front of the door.
const DOOR_ROOM := 3.0


## Homes `[{"id", "x", "z", "plaetze", "tuer_x", "tuer_z", "yaw"}]` from [placements];
## the door faces the nearest street of [map].
static func of(placements: Array[GlbPlacement], map: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var walls := FootprintGrid.from([], placements)
	var houses: Array[GlbPlacement] = []
	var centers := PackedVector2Array()
	for p: GlbPlacement in placements:
		if not SEATS.has(p.group) or p.footprint.size() < 3:
			continue
		if not FlatDoors.has_flats("%s/%s" % [p.group, p.model]):
			continue
		houses.append(p)
		centers.append(BuildingOverrides.centroid_of(p.footprint))
	var streets: Array[Dictionary] = []
	if map != null:
		streets = MapGeometry.nearest_streets(map, centers)
	for i: int in houses.size():
		var p := houses[i]
		var c := centers[i]
		var home := {
			"id": "%s/%s@%d,%d" % [p.group, p.model, roundi(c.x), roundi(c.y)],
			"x": c.x,
			"z": c.y,
			"plaetze": int(SEATS[p.group]),
		}
		home.merge(_door_to({} if map == null else streets[i], p.footprint, c))
		home["start"] = not POOR_START.has(p.group) and _door_free(home, walls)
		out.append(home)
	return out


## Room in front of the door of [param home], or does a neighbour stand there?
static func _door_free(home: Dictionary, walls: FootprintGrid) -> bool:
	var out := Vector2.from_angle(PI * 0.5 - float(home["yaw"]))
	var at := Vector2(float(home["tuer_x"]), float(home["tuer_z"])) + out * DOOR_ROOM * 0.5
	var half := Vector2.ONE * DOOR_ROOM * 0.5
	return not walls.overlaps(ParkPlanner.rect_polygon(Rect2(at - half, half * 2.0)))


## The homes new players may get; all of them where none is good enough.
static func starts(homes: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = homes.filter(
		func(h: Dictionary) -> bool: return bool(h.get("start", true))
	)
	return homes if out.is_empty() else out


## Door point in front of the facade towards the nearest street: {tuer_x, tuer_z, yaw}.
static func door(footprint: PackedVector2Array, c: Vector2, map: MapData) -> Dictionary:
	return _door_to({} if map == null else MapGeometry.nearest_street(map, c), footprint, c)


static func _door_to(street: Dictionary, footprint: PackedVector2Array, c: Vector2) -> Dictionary:
	var toward: Vector2 = street["pos"] if not street.is_empty() else c + Vector2(0, 1)
	var best := c
	var best_d := INF
	for i: int in footprint.size():
		var a := footprint[i]
		var b := footprint[(i + 1) % footprint.size()]
		var f := Geometry2D.get_closest_point_to_segment(toward, a, b)
		var d := f.distance_squared_to(toward)
		if d < best_d:
			best_d = d
			best = f
	var out_dir := (best - c).normalized() if best != c else Vector2(0, 1)
	var at := best + out_dir * DOOR_GAP
	return {"tuer_x": at.x, "tuer_z": at.y, "yaw": atan2(out_dir.x, out_dir.y)}


## Start spot `lage` inside [player_id]'s apartment (its house door as position);
## {} without an apartment.
static func spot_of(
	life: Dictionary, homes: Array[Dictionary], player_id: String = ""
) -> Dictionary:
	var id := home_id(life)
	if id.is_empty():
		return {}
	for h: Dictionary in homes:
		if str(h["id"]) == id:
			return {
				"x": float(h["tuer_x"]),
				"z": float(h["tuer_z"]),
				"yaw": float(h["yaw"]),
				"modus": PlayerModeSwitch.Mode.FUSS,
				"ort": ServerPlace.home_of(player_id).merged({"haus": id}),
			}
	return {}


## [method solo_start] for the world [param world]: its buildings and [param map]; {} without.
## With an apartment in [param life] (the local server already gave one) it starts there.
static func solo_start_of(world: Node, map: MapData, life: Dictionary = {}) -> Dictionary:
	var path := "PixelViewport/SubViewport/Scene3D/Buildings"
	var buildings := world.get_node_or_null(path) as CityBuildings
	if buildings == null or map == null:
		return {}
	var homes := of(buildings.placements, map)
	var own := spot_of(life, homes, GameMessage.LOCAL_PLAYER)
	return own if not own.is_empty() else _solo_home(homes, Vector2.INF, GameMessage.LOCAL_PLAYER)


## Single player: start in an apartment of a random house (same rule as in multiplayer,
## without other players); [param near] set picks the house nearest to it instead (tests).
## {} if the map has no homes.
static func solo_start(
	placements: Array[GlbPlacement], map: MapData, near: Vector2, player_id: String
) -> Dictionary:
	return _solo_home(of(placements, map), near, player_id)


static func _solo_home(homes: Array[Dictionary], near: Vector2, player_id: String) -> Dictionary:
	if homes.is_empty():
		return {}
	if near == Vector2.INF:
		homes = starts(homes)
		near = random_near(homes)
	var life := LifeRules.assign_home({}, homes, [], near)
	var spot := spot_of(life, homes, player_id)
	if spot.is_empty():
		# Without the Rust library: simply the nearest house.
		var best: Dictionary = homes[0]
		for h: Dictionary in homes:
			var d := Vector2(float(h["x"]), float(h["z"])).distance_to(near)
			if d < Vector2(float(best["x"]), float(best["z"])).distance_to(near):
				best = h
		life = {"immobilien": [{"id": "wohnung@" + str(best["id"]), "typ": "wohnung"}]}
		spot = spot_of(life, homes, player_id)
	return spot


## House id of the primary apartment in [life] ("" without).
static func home_id(life: Dictionary) -> String:
	for i: Variant in life.get("immobilien", []):
		if i is Dictionary and str((i as Dictionary).get("typ", "")) == "wohnung":
			return str((i as Dictionary).get("id", "")).trim_prefix("wohnung@")
	return ""


## Start spot of a new [param player]: gets a primary apartment among [param homes] (not one of
## the other [param players]') and starts at its door; without homes at [param spawn]. A map
## with several player starts spreads the players over them ([method ServerSpawn.choose]).
static func start_spot(
	players: Array, player: PlayerRecord, homes: Array[Dictionary], spawn: Dictionary
) -> Dictionary:
	if homes.is_empty():
		return ServerSpawn.choose(spawn, spawn)
	var taken: Array = []
	for other: PlayerRecord in players:
		if other != player:
			var id := home_id(other.leben)
			if not id.is_empty():
				taken.append(id)
	var good := starts(homes)
	player.leben = LifeRules.assign_home(player.leben, good, taken, random_near(good))
	var at := spot_of(player.leben, homes, player.id)
	return ServerSpawn.choose(spawn if at.is_empty() else at, spawn)  # several starts: in turn


## Center of a random house: the apartment choice takes the nearest one among the least
## occupied houses, so every new player lives somewhere else in the city.
static func random_near(homes: Array[Dictionary]) -> Vector2:
	var h: Dictionary = homes[randi() % homes.size()]
	return Vector2(float(h["x"]), float(h["z"]))
