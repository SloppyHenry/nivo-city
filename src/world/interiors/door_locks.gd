class_name DoorLocks
extends Node
## The locked doors around the player, as the server names them ([DoorDesk]): the street door of a
## home that is sold whole stays shut and solid, in a shop house the door to the stairs does.
## Whoever is inside can always walk out. Apartment doors only ask [method mark]. Nothing happens
## here while the server sends no locks.

## The player stands at locked door [param address] (a bell or a tool can offer itself there).
signal reached(address: String)

## Doors within this distance (m) are looked after.
const NEAR := 14.0
## At the door (m).
const AT := 1.7
## Somebody who came out holds the door open until this far away (m), not to be caught in it.
const CLEAR := 1.3
## While the player waits at a locked door the server is asked again this often (ms).
const ASK_MS := 2000
const BODY := "Schloss"
const STAIRS := "_tuer_treppe_e0"
const THICK := 0.12
const TEXT := {"de": "Abgeschlossen", "en": "Locked"}

## Origins (xz) of the houses whose street door is held shut ([EntranceDoors]).
static var _held: PackedVector2Array = []

var flats: InteriorFlats
var streamer: InteriorStreamer
## House id -> {zu: {address: true}, bis} of the houses the server told about.
var _houses := {}
## Site -> whether the player is on the way out.
var _leaving := {}
var _at := ""
var _next_ask := 0


func for_flats(of: InteriorFlats, rooms: InteriorStreamer) -> DoorLocks:
	name = "Schloesser"
	flats = of
	streamer = rooms
	return self


static func text() -> String:
	return TEXT["en" if TranslationServer.get_locale().to_lower().begins_with("en") else "de"]


## Whether the street door of the house at [param origin] is held shut.
static func holds(origin: Vector3) -> bool:
	return _held.has(Vector2(origin.x, origin.z))


## The server's `schloss` of [param house]; {} = its doors have no locks.
func take(house: String, locks: Dictionary) -> void:
	if locks.is_empty():
		_houses.erase(house)
		return
	var shut := {}
	for address: Variant in locks.get("zu", []):
		shut[str(address)] = true
	_houses[house] = {"zu": shut, "bis": int(locks.get("bis", 0))}


## Whether door [param address] is locked for the player.
func is_shut(address: String) -> bool:
	var house: Dictionary = _houses.get(address.get_slice("#", 0), {})
	return not house.is_empty() and (house["zu"] as Dictionary).has(address)


## [param info] ([method FlatInfo.of]) with `schloss`: whether the door is locked; without the
## field where the server sends no locks.
func mark(info: Dictionary) -> Dictionary:
	var address := str(info.get("adresse", ""))
	if _houses.has(address.get_slice("#", 0)):
		info["schloss"] = is_shut(address)
	return info


func _exit_tree() -> void:
	_held.clear()


func _physics_process(_delta: float) -> void:
	_held.clear()
	if _houses.is_empty():
		return
	var p := RevolvingDoors.focus
	var at := ""
	for site: int in streamer.loaded():
		var address := flats.house_doors.open_address(site)
		var room := streamer.room_of(site)
		if address.is_empty() or room == null or not p.is_finite():
			continue
		if streamer.door_distance(site, p) > NEAR and not room.contains(p):
			continue
		_ask_for(address)
		if _tend(site, room, address, p):
			at = address
	_stand_at(at)


## Holds or frees the door of the house [param site]; true if the player at [param p] stands
## before it and it is locked.
func _tend(site: int, room: InteriorRoom, address: String, p: Vector3) -> bool:
	var shut := is_shut(address)
	var model := address.get_slice("@", 0)
	if HouseKind.of(model) == HouseKind.SHOP:
		return _tend_stairs(room, shut, p)
	var far := streamer.door_distance(site, p)
	if room.contains(p):
		_leaving[site] = true
	elif far > CLEAR:
		_leaving.erase(site)
	var hold := shut and not _leaving.has(site)
	if hold:
		_held.append(Vector2(room.position.x, room.position.z))
	_body(room, model, hold)
	return hold and far < AT


## The door from the shop to the stairs. A model without it has no private part to lock.
func _tend_stairs(room: InteriorRoom, shut: bool, p: Vector3) -> bool:
	var leaf := _stairs_leaf(room)
	if leaf == null:
		return false
	leaf.hold(_to_stairs(room, leaf) if shut else Vector3.ZERO)
	return shut and not leaf.is_open and leaf.middle().distance_to(p) < AT


static func _stairs_leaf(room: InteriorRoom) -> InteriorLeaf:
	var holder := room.floor_node()
	holder = holder.get_node_or_null(InteriorLeaves.NODE_NAME) if holder != null else null
	for leaf: Node in holder.get_children() if holder != null else []:
		if str(leaf.name).ends_with(STAIRS):
			return leaf as InteriorLeaf
	return null


## Direction through [param leaf] to the stairwell, in the room; across the leaf, so that it says
## on which side somebody stands.
static func _to_stairs(room: InteriorRoom, leaf: InteriorLeaf) -> Vector3:
	var door := room.to_local(leaf.middle())
	for r: Dictionary in room.model.rooms():
		if r.get("typ") == "treppenhaus" and int(r.get("etage", 0)) == 0:
			var x := (float(r["x"][0]) + float(r["x"][1])) * 0.5 - door.x
			var z := -(float(r["y"][0]) + float(r["y"][1])) * 0.5 - door.z
			return Vector3(0, 0, signf(z)) if leaf.is_along_x() else Vector3(signf(x), 0, 0)
	return Vector3.ZERO


## The solid leaves of the street door of [param room], made the first time it is held.
static func _body(room: InteriorRoom, model: String, hold: bool) -> void:
	var body := room.get_node_or_null(BODY) as StaticBody3D
	if body == null and not hold:
		return
	if body == null:
		body = StaticBody3D.new()
		body.name = BODY
		for part: Dictionary in EntranceDoors.parts(model):
			if not str(part["name"]).contains(EntranceDoors.HANDLE):
				body.add_child(_leaf_shape(part))
		room.add_child(body)
	for shape: CollisionShape3D in body.get_children():
		shape.disabled = not hold


static func _leaf_shape(part: Dictionary) -> CollisionShape3D:
	var box: AABB = (part["xf"] as Transform3D) * (part["mesh"] as Mesh).get_aabb()
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = box.size.max(Vector3.ONE * THICK)
	shape.shape = solid
	shape.position = box.get_center()
	return shape


## Asks about a house not known yet, and again when a door that was open for a while shuts.
func _ask_for(address: String) -> void:
	var house := address.get_slice("#", 0)
	var known: Dictionary = _houses.get(house, {})
	var until := int(known.get("bis", 0))
	if not flats.houses.has(house):
		flats.houses[house] = {}
		flats.house_wanted.emit(house)
	elif until > 0 and Time.get_unix_time_from_system() >= until:
		known["bis"] = 0
		flats.house_wanted.emit(house)


## Somebody may open from inside: whoever waits at the door learns of it.
func _stand_at(address: String) -> void:
	if address != _at:
		_at = address
		if not address.is_empty():
			flats.show_message(text())
			reached.emit(address)
	if not address.is_empty() and Time.get_ticks_msec() >= _next_ask:
		_next_ask = Time.get_ticks_msec() + ASK_MS
		flats.house_wanted.emit(address.get_slice("#", 0))
