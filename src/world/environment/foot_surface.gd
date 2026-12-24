class_name FootSurface
extends Node
## Tells which ground a foot stands on, for the footstep sounds ([Footsteps]).
## Every machine answers from its own map and the server's weather, so all
## players hear the same steps without extra network data.

const GROUP := &"foot_surface"
const CONCRETE := "concrete"
const GRASS := "grass"
const SNOW := "snow"
const WOOD := "wood"
## Snow cover from which steps crunch.
const SNOW_FROM := 0.3
## How far (m) a street surface may lie from the foot to count.
const STREET_REACH := 0.6

## Buildings with walkable interiors; null without.
var interiors: InteriorGame = null


func _enter_tree() -> void:
	add_to_group(GROUP)


## Ground kind at world position [param p]: one of the constants above.
func kind_at(p: Vector3) -> String:
	if interiors != null and interiors.metro != null and interiors.metro.walk.below():
		return CONCRETE
	if _indoors(p):
		return WOOD
	if _snow_cover() >= SNOW_FROM:
		return SNOW
	var road := _road()
	if road == null:
		return CONCRETE
	var y := road.height_at(p.x, p.z, p.y)
	if not is_nan(y) and absf(y - p.y) <= STREET_REACH:
		return CONCRETE
	var life := _life()
	return GRASS if life.ground == null or life.ground.is_green(p) else CONCRETE


func _indoors(p: Vector3) -> bool:
	if interiors == null:
		return false
	if interiors.home.is_inside() or interiors.flats.is_inside():
		return true
	for site: int in interiors.streamer.loaded():
		var room := interiors.streamer.room_of(site)
		if room != null and room.contains(p):
			return true
	return false


func _snow_cover() -> float:
	if not is_inside_tree():
		return 0.0
	var view := get_tree().get_first_node_in_group(WeatherView.GROUP) as WeatherView
	return 0.0 if view == null else float(view.now.get("schneedecke", 0.0))


func _life() -> CityLife:
	var scene := get_parent()
	return null if scene == null else scene.get_node_or_null("CityLife") as CityLife


func _road() -> RoadHeight:
	var life := _life()
	return null if life == null else life.road
