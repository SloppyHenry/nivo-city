class_name ParkingGround
extends RefCounted
## How high a car park stands: on the highest point of the terrain below it, so that no ground
## comes through its floors (houses stand on the lowest one). The game lifts its buildings
## itself ([HouseCells]); the server asks [method lifted] and [method all_lifted].


## Height for the site with footprint [param foot] around [param origin].
static func height(ground: GroundHeight, origin: Vector2, foot: PackedVector2Array) -> float:
	var top := ground.height_at(origin.x, origin.y)
	for i: int in foot.size():
		var a := foot[i]
		var half := a.lerp(foot[(i + 1) % foot.size()], 0.5)
		top = maxf(top, ground.height_at(a.x, a.y))
		top = maxf(top, ground.height_at(half.x, half.y))
	return maxf(top, 0.0)


## Height for any building: car parks by [method height], houses as ever.
static func of_building(
	group: String, ground: GroundHeight, origin: Vector2, foot: PackedVector2Array
) -> float:
	if group == ParkingModels.GROUP:
		return height(ground, origin, foot)
	return TerrainFollow.house_height(ground, origin, foot)


## [param list] with car parks and airports on the terrain of the map behind [param plan_path], everything
## else unchanged. The placements that came in stay as they are.
static func lifted(list: Array[GlbPlacement], plan_path: String) -> Array[GlbPlacement]:
	if not list.any(ParkingDecks.has):
		return list
	var map := MapSource.map_for(plan_path)
	var field := TerrainCodec.decode(map.terrain) if map != null else null
	if field == null:
		return list
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in list:
		out.append(_on(field, p) if ParkingDecks.has(p) else p)
	return out


## [param list] (houses) on the terrain of the map behind [param plan_path], for counters that
## compare heights with those of players; the same list on a flat map.
static func on_map(list: Array[GlbPlacement], plan_path: String) -> Array[GlbPlacement]:
	var map := MapSource.map_for(plan_path) if not list.is_empty() else null
	var field := TerrainCodec.decode(map.terrain) if map != null else null
	return list if field == null else all_lifted(list, field, true)


## Copies of [param list] on the terrain [param ground], each where the game puts it
## ([HouseCells]); [param houses] false: small stuff, which stands on its own spot.
static func all_lifted(
	list: Array[GlbPlacement], ground: GroundHeight, houses: bool
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in list:
		var stays := p.group == IslandPlanner.GROUP or p.on_profile
		out.append(p if stays else _on(ground, p, houses))
	return out


static func _on(ground: GroundHeight, p: GlbPlacement, house := true) -> GlbPlacement:
	var out := GlbPlacement.new()
	out.group = p.group
	out.model = p.model
	out.area_name = p.area_name
	out.footprint = p.footprint
	out.transform = p.transform
	var origin := Vector2(p.transform.origin.x, p.transform.origin.z)
	var foot := p.footprint if house else PackedVector2Array()
	# The game's own placements may stand there already ([HouseCells]).
	var done := float(p.get_meta(&"ty", 0.0))
	out.transform.origin.y += of_building(p.group, ground, origin, foot) - done
	return out
