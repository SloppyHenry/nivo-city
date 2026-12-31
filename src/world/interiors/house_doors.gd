class_name HouseDoors
extends RefCounted
## Street doors of the houses that are bought and rented whole ([method FlatDoors.is_house]).
## Such a house is not walked into: its door works like an apartment door, address
## `<house>#0.<storeys>`, and the house plan from Rust is placed behind it. A house with rooms of
## its own ([method HomeRules.house_storeys]) is `offen`: one walks in, its door only sells.

const REACH := 1.8

var _list: Array[Dictionary] = []
## Site -> its door in the space of the house.
var _spots := {}


## Models of the houses whose own rooms are open; the list is in Rust (`hausraeume.rs`), no tool
## adds to it.
static func open_models() -> Array:
	if not ClassDB.class_has_method(HomeRules.NATIVE, &"open_houses"):
		return []
	return JSON.parse_string(str(ClassDB.class_call_static(HomeRules.NATIVE, &"open_houses")))


## Whether houses of [param model_key] are bought whole and never walked into: no room of theirs
## is loaded, so the door on the street stays shut.
static func stays_shut(model_key: String) -> bool:
	return FlatDoors.house_levels(model_key) > 0 and not open_models().has(model_key)


## Registers [param site] if its model is a house; true if its door stays shut.
func add(
	site: int, house_id: String, model_key: String, xf: Transform3D, entry: Dictionary
) -> bool:
	var levels := FlatDoors.house_levels(model_key)
	var doors: Array = entry.get("tueren", [])
	if levels <= 0 or doors.is_empty():
		return false
	var door: Dictionary = doors[0]
	var out := (xf.basis * (door["richtung"] as Vector3)).normalized()
	var address := FlatDoors.address(house_id, 0, levels)
	var open := not HomeRules.house_storeys(address).is_empty()
	_spots[site] = door["pos"]
	(
		_list
		. append(
			{
				"site": site,
				"haus": house_id,
				"stock": 0,
				"nr": levels,
				"ganz": true,
				"offen": open,
				"adresse": address,
				"welt": xf * (door["pos"] as Vector3),
				"welt_rein": -out,
				"breite": 0.0,
				"tiefe": 0.0,
			}
		)
	)
	return not open


## The terrain has lifted the house [param site] to [param xf] since: its door goes along.
func follow(site: int, xf: Transform3D) -> void:
	for d: Dictionary in _list:
		if d["site"] == site:
			d["welt"] = xf * (_spots[site] as Vector3)


## Address of the house [param site] one walks into, "" for all others.
func open_address(site: int) -> String:
	for d: Dictionary in _list:
		if d["site"] == site and d["offen"]:
			return str(d["adresse"])
	return ""


## Street door near world point [param p]; {} if none.
func at(p: Vector3) -> Dictionary:
	for d: Dictionary in _list:
		var w: Vector3 = d["welt"]
		if Vector2(w.x - p.x, w.z - p.z).length() <= REACH and absf(w.y - p.y) < 1.5:
			return d.duplicate()
	return {}


func size() -> int:
	return _list.size()
