class_name InteriorFlats
extends Node
## The apartments behind every door of every upper floor ([FlatDoors]). At a door: who lives
## there, the price, and the actions (view, buy, own use, rent out, sell). Walking in opens
## the apartment ([InteriorFlatModel]) at the real door, turned like the unit, so its windows
## look onto the real street; the building's shell is hidden meanwhile, because the
## apartment may be bigger than the unit.

signal action_requested(action: String, address: String)
signal house_wanted(house_id: String)
## Walked into (or out of, "") an apartment; [param plan_min]: its least size for the plan.
signal flat_changed(address: String, plan_min: Vector2)

const REACH := 1.6
const FADE := 0.2
const LOAD_TIMEOUT_MS := 15000
## The plan reaches this far beyond the unit, so the windows sit outside the facade.
const DEPTH_EXTRA := 1.2
## Arrival this far behind the door, so the camera has room between figure and door.
const STEP_IN := 1.2
## City pieces that only touch the apartment this far (m) stay.
const TOUCH := 0.15

var my_id := ""
## House id -> the server's `wohnungen` of that house.
var houses: Dictionary = {}
## Open apartment in the streamer, -1 if none.
var house_doors := HouseDoors.new()
## Doors locked for the player ([DoorLocks]).
var locks := DoorLocks.new()
var site := -1
var address := ""
var busy := false
## The city with its buildings ([CityBuildings]).
var city: Node = null
## Neighbours switched off because the open apartment reaches into them.
var _neighbours: InteriorCityShell = null
var _streamer: InteriorStreamer = null
var _fade := ColorRect.new()
var _message := HudToast.new("WohnungHinweis")
## Door we came through: {site, stock, pos, rein, haus, adresse}.
var _from: Dictionary = {}


func setup(streamer: InteriorStreamer, hud: CanvasLayer) -> void:
	_streamer = streamer
	_fade.color = NeonPalette.NIGHT_SKY
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_fade)
	hud.add_child(_message)
	add_child(locks.for_flats(self, streamer))


## Shows a refusal of the server for a few seconds.
func show_message(text: String) -> void:
	_message.say(text, 3.0)


## The open apartment, null outside.
func room() -> InteriorRoom:
	return _streamer.room_of(site) if site >= 0 else null


func is_inside() -> bool:
	return site >= 0


## Place to report while inside: the floor of the building.
func place() -> Dictionary:
	return {"gebaeude": str(_from.get("haus", "")), "stock": int(_from.get("stock", 0))}


## The server's state of [param house_id] arrived: plates get their colours again.
func take_house(house_id: String, flats: Dictionary) -> void:
	houses[house_id] = flats
	for i: int in _streamer.site_count():
		var r := _streamer.room_of(i)
		if r != null:
			for n: Node in r.find_children("Wohnungstueren*", "", false, false):
				n.queue_free()


## Door at world point [p] on the current floor of [b_site], with its address; {} if none.
func door_at(b_site: int, house_id: String, p: Vector3) -> Dictionary:
	var street := house_doors.at(p)
	if not street.is_empty():
		if not houses.has(street["haus"]):
			houses[street["haus"]] = {}
			house_wanted.emit(str(street["haus"]))
		return street
	var r := _streamer.room_of(b_site) if b_site >= 0 else null
	if r == null or r.model == null or r.current_floor < 1 or house_id.is_empty():
		return {}
	var floor_index := r.current_floor
	var doors := FlatDoors.of(r.model, floor_index)
	if not houses.has(house_id):
		houses[house_id] = {}
		house_wanted.emit(house_id)
	_decorate(r, house_id, doors)
	var local := r.to_local(p)
	if absf(local.y - r.floor_y(floor_index)) > 1.5:
		return {}
	var d := FlatDoors.nearest(doors, local, REACH)
	if d.is_empty():
		return {}
	d = d.duplicate()
	d["site"] = b_site
	d["stock"] = floor_index
	d["haus"] = house_id
	d["adresse"] = FlatDoors.address(house_id, floor_index, int(d["nr"]))
	# A hotel room is no apartment; whoever still owns one (no other house had room) keeps it.
	if not FlatDoors.has_flats(house_id) and not (houses[house_id] as Dictionary).has(d["adresse"]):
		return {}
	return d


func info_of(flat_address: String) -> Dictionary:
	var house := flat_address.get_slice("#", 0)
	return locks.mark(FlatInfo.of(flat_address, houses.get(house, {}), my_id))


## Hint at door [d], or at the apartment door from inside ([d] = {}).
func hint(d: Dictionary) -> Array[String]:
	var addr := address if d.is_empty() else str(d["adresse"])
	var unit := addr.get_slice("#", 1)
	return FlatInfo.hint(info_of(addr), unit, d.is_empty(), int(Time.get_unix_time_from_system()))


## Hint texts at world point [p]: at a door of [b_site] or at the exit inside.
func hint_here(b_site: int, house_id: String, p: Vector3) -> Array[String]:
	var out: Array[String] = []
	if is_inside():
		return hint({}) if at_exit(p) else out
	var d := door_at(b_site, house_id, p)
	if not d.is_empty() and not d.get("offen", false):  # [HouseHome] has a prompt of its own
		out = hint(d)
	return out


## Keys F (interact), E and R at a door of [b_site] or at the exit; true if handled.
func input(event: InputEvent, b_site: int, house_id: String, body: Node3D) -> bool:
	var code := "F" if event.is_action_pressed("interact") else ""
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode in [KEY_E, KEY_R]:
		code = "E" if k.physical_keycode == KEY_E else "R"
	if code.is_empty():
		return false
	if is_inside():
		return at_exit(body.global_position) and key(code, {}, body)
	var d := door_at(b_site, house_id, body.global_position)
	return not d.is_empty() and key(code, d, body)


## Inside: is [p] at the apartment door?
func at_exit(p: Vector3) -> bool:
	var r := _streamer.room_of(site) if site >= 0 else null
	if r == null or r.model == null:
		return false
	var door := r.to_global(r.door_point())
	return Vector2(door.x - p.x, door.z - p.z).length() <= REACH


## Key [code] ("F", "E" or "R") at door [d] ({} = from inside). True if handled.
func key(code: String, d: Dictionary, body: Node3D) -> bool:
	if busy:
		return false
	var addr := address if d.is_empty() else str(d["adresse"])
	var info := info_of(addr)
	match code:
		"F":
			if d.is_empty():
				leave(body)
				return true
			if FlatInfo.can_enter(info) and not d.get("offen", false):
				enter(d, body)
				return true
		"E":
			var act := FlatInfo.main_action(info)
			if not act.is_empty():
				action_requested.emit(str(act["aktion"]), addr)
				return true
		"R":
			if info.get("wer") == FlatInfo.MINE:
				action_requested.emit("verkaufen", addr)
				return true
	return false


## Fade out, open the apartment of door [d] at its real place, put [body] in, fade in.
func enter(d: Dictionary, body: Node3D) -> void:
	busy = true
	var r := _streamer.room_of(int(d["site"]))
	var leaf := InteriorLeaves.unit_leaf(r, int(d["nr"])) if not d.has("welt") else null
	if leaf != null:
		await FlatDoors.swing(leaf, true).finished
	await _fade_to(1.0)
	_from = d.duplicate()
	address = str(d["adresse"])
	var model_key := "wohnung:" + address
	var catalog := _streamer.loader.catalog
	if not catalog.has(model_key):
		var min_size := Vector2(float(d["breite"]), float(d["tiefe"]) + DEPTH_EXTRA)
		catalog.put(model_key, InteriorFlatModel.entry_for(address, min_size))
	var entry := catalog.entry(model_key)
	var door_local: Vector3 = (entry["tueren"] as Array)[0]["pos"]
	var at: Vector3 = d.get("welt", Vector3.ZERO)
	var rein: Vector3 = d.get("welt_rein", Vector3.ZERO)
	if not d.has("welt"):
		at = r.to_global((d["pos"] as Vector3) + Vector3(0, r.floor_y(int(d["stock"])), 0))
		rein = (r.global_basis * (d["rein"] as Vector3)).normalized()
	var basis := Basis(Vector3.UP, atan2(rein.x, rein.z))
	_from["welt"] = at
	_from["welt_rein"] = rein
	# The floor of a house lies above paving, lawn and paths, else they show in its rooms.
	var sunk := 0.19 if d.has("welt") else 0.3
	var xf := Transform3D(basis, at - basis * (door_local + Vector3(0, sunk, 0)))
	_streamer.hide_building(int(d["site"]), true)
	for i: int in _streamer.loaded().duplicate():
		_streamer.close(i)  # their lift shafts and lamps run through all storeys
	site = _streamer.open_at(model_key, xf)
	var t_end := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while _streamer.room_of(site) == null and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	var flat := _streamer.room_of(site)
	if flat != null:
		_neighbours = InteriorCityShell.reaching_into(city, xf, flat.model.bounds.grow(-TOUCH))
		_neighbours.set_shown(false)
		GrassField.keep_out(get_tree(), xf, flat.model.bounds)
		flat.add_child(FlatDoors.home_leaf(door_local + Vector3(0, 0.25, 0.1), Vector3.BACK))
		FlatRoomDoors.hang(flat)
		body.global_position = flat.to_global(flat.arrival() + Vector3(0, 0, STEP_IN))
		InteriorHome._face(body, atan2(rein.x, rein.z))
	flat_changed.emit(address, entry["min"] as Vector2)
	await _fade_to(0.0)
	busy = false


## Back into the hallway in front of the apartment door.
func leave(body: Node3D) -> void:
	if site < 0:
		return
	busy = true
	await _fade_to(1.0)
	_streamer.close(site)
	if _neighbours != null:
		_neighbours.set_shown(true)
		GrassField.keep_out(get_tree())
		_neighbours = null
	site = -1
	flat_changed.emit("", Vector2.ZERO)
	var b_site := int(_from["site"])
	var stock := int(_from["stock"])
	_streamer.hide_building(b_site, false)
	if not bool(_from.get("ganz", false)):
		_streamer.request_floor(b_site, stock)
	var t_end := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while not bool(_from.get("ganz", false)) and Time.get_ticks_msec() < t_end:
		var r := _streamer.room_of(b_site)
		if r != null and r.current_floor == stock:
			break
		await get_tree().process_frame
	var rein: Vector3 = _from["welt_rein"]
	body.global_position = (_from["welt"] as Vector3) - rein * 0.9
	InteriorHome._face(body, atan2(-rein.x, -rein.z))
	address = ""
	await _fade_to(0.0)
	busy = false


## Number plates on the current floor in the colour of their owner: on the leaves of the
## model, on leaves of their own where it has none (generated buildings).
func _decorate(r: InteriorRoom, house_id: String, doors: Array[Dictionary]) -> void:
	var own := doors.any(func(d: Dictionary) -> bool: return not d.has("blatt"))
	var holder_name := "Wohnungstueren%d" % r.current_floor
	var holder: Node3D = null
	if own and not r.has_node(holder_name):
		for n: Node in r.find_children("Wohnungstueren*", "", false, false):
			n.queue_free()
		holder = Node3D.new()
		holder.name = holder_name
		r.add_child(holder)
	for d: Dictionary in doors:
		var label := "%d.%d" % [r.current_floor, int(d["nr"])]
		var addr := FlatDoors.address(house_id, r.current_floor, int(d["nr"]))
		var plate := FlatInfo.plate(houses.get(house_id, {}), addr, my_id)
		if d.has("blatt"):
			var leaf := InteriorLeaves.unit_leaf(r, int(d["nr"])) as InteriorLeaf
			if leaf != null:
				leaf.set_plate(plate)
		elif holder != null:
			var pos: Vector3 = d["pos"] + Vector3(0, r.floor_y(r.current_floor) - 0.05, 0)
			holder.add_child(FlatDoors.hall_leaf(pos, d["rein"], label, plate))


func _fade_to(alpha: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", alpha, FADE)
	await tw.finished
