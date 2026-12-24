class_name ShopSpot
extends Node
## Where the player on foot stands among the shops ([ShopMap]): the counter or vending machine
## in reach, for the order card ([ShopOrder]). Shops with a sales room are walked through
## ([StoreUse]) and need nothing at the door.

## The card is offered this close to the counter spot (m).
const REACH := 2.5
## Largest height difference (m) between the figure and a shop door it can use.
const MAX_DY := 2.5

var map: ShopMap
var kinds: Dictionary = {}
var modes: PlayerModeSwitch
var client: GameClient
var sounds: ShopSounds
var _site: Dictionary = {}
## Kinds at the server's prices and the percentage they were read at.
var _priced: Dictionary = {}
var _percent := -1


func setup(p_map: ShopMap, p_modes: PlayerModeSwitch, p_client: GameClient) -> void:
	map = p_map
	modes = p_modes
	client = p_client
	for k: Variant in ShopRules.catalog():
		if k is Dictionary:
			kinds[str(k["id"])] = k
	sounds = ShopSounds.new()
	sounds.name = "LadenToene"
	add_child(sounds)


func _physics_process(_delta: float) -> void:
	_site = {} if MouseCapture.blocked(get_tree()) else nearest()


## The shop or machine the player on foot stands at; {} if none.
func nearest() -> Dictionary:
	var avatar := modes.avatar if modes != null else null
	if map == null or avatar == null or not avatar.is_inside_tree() or not avatar.visible:
		return {}
	return pick(map.sites, avatar.position)


## The site in reach of [param at] on the same floor; {} if none. A home instance lies far
## below the street, right under shop doors in xz: those must not catch the use key there.
static func pick(sites: Array, at: Vector3) -> Dictionary:
	var best := {}
	var best_d := REACH
	for site: Dictionary in sites:
		if absf(float(site.get("y", at.y)) - at.y) > MAX_DY:
			continue
		var d := Vector2(float(site["x"]) - at.x, float(site["z"]) - at.z).length()
		if d <= best_d:
			best_d = d
			best = site
	return best


## The counter or machine in reach; {} if none, also at a shop one walks through.
func counter() -> Dictionary:
	if _site.is_empty() or StoreRules.walkable(map.model_of(str(_site["id"])), _kind()):
		return {}
	return _site


## The kind [param id] with the server's prices.
func priced(id: String) -> Dictionary:
	var settings: Dictionary = client.state.life.get("laeden", {})
	var percent := int(settings.get("preis_prozent", ShopRules.NORMAL_PERCENT))
	if percent != _percent:
		_percent = percent
		_priced = {}
		for k: Variant in ShopRules.catalog(percent):
			if k is Dictionary:
				_priced[str(k["id"])] = k
	return _priced.get(id, kinds.get(id, {}))


## How far (m) the player is from the shop in reach; INF without one.
func distance() -> float:
	if _site.is_empty() or modes.avatar == null:
		return INF
	var at := modes.avatar.position
	return Vector2(float(_site["x"]) - at.x, float(_site["z"]) - at.z).length()


func _kind() -> Dictionary:
	return kinds.get(str(_site.get("art", "")), {})
