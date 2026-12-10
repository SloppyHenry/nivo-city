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


## Homes `[{"id", "x", "z", "plaetze", "tuer_x", "tuer_z", "yaw"}]` from [placements];
## the door faces the nearest street of [map].
static func of(placements: Array[GlbPlacement], map: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: GlbPlacement in placements:
		if not SEATS.has(p.group) or p.footprint.size() < 3:
			continue
		var c := BuildingOverrides.centroid_of(p.footprint)
		var home := {
			"id": "%s/%s@%d,%d" % [p.group, p.model, roundi(c.x), roundi(c.y)],
			"x": c.x,
			"z": c.y,
			"plaetze": int(SEATS[p.group]),
		}
		home.merge(door(p.footprint, c, map))
		out.append(home)
	return out


## Door point in front of the facade towards the nearest street: {tuer_x, tuer_z, yaw}.
static func door(footprint: PackedVector2Array, c: Vector2, map: MapData) -> Dictionary:
	var street := {} if map == null else MapGeometry.nearest_street(map, c)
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


## Single player: start in an apartment of the house nearest to [near] (same rule
## as in multiplayer, without other players). {} if the map has no homes.
static func solo_start(
	placements: Array[GlbPlacement], map: MapData, near: Vector2, player_id: String
) -> Dictionary:
	var homes := of(placements, map)
	if homes.is_empty():
		return {}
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
