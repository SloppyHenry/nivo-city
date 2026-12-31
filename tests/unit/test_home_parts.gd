extends "res://tests/test_case.gd"
## Moving and switched parts of the furniture ([HomeParts]), the things in it ([HomeGoods]) and
## the light switches ([HomeLights]): model, list and server belong together.

const KEY := "innen/wohnen/einzimmer"
const MODELS := "res://assets/models/innen/wohnungsmoebel/%s.glb"


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	core.record("anna").place = ServerPlace.home_of("anna")
	return core


static func _add(core: ServerCore, teil: String, uid: String) -> void:
	var piece := {"uid": uid, "teil": teil, "x": 0.0, "y": 0.0, "z": 0.0, "rot": 0}
	piece.merge({"farbe": "standard", "wand": "", "auf": ""})
	(core.homes_state["eintraege"]["anna"]["moebel"] as Array).append(piece)


static func _press(core: ServerCore, uid: String, part: String) -> Dictionary:
	for m: Dictionary in core.handle(HomeMessage.use_part(20, "anna", "anna", uid, part)):
		if str(m["typ"]) in [HomeMessage.MOEBEL_GENUTZT, GameMessage.FEHLER]:
			return m
	return {}


func test_every_control_finds_its_parts_in_the_model() -> void:
	if not HomeRules.available():
		return
	var table := HomeRules.parts_table()
	assert_true(table.size() > 100, "controls of the furniture: %d" % table.size())
	for teil: String in table:
		var node := HomeFurnishing.instantiate_piece(teil)
		for c: Dictionary in table[teil]:
			var names: Array = c.get("zeigt", []) + c.get("versteckt", [])
			names += c.get("bewegt", []).map(func(m: Array) -> String: return m[0])
			names += c.get("dreht", []).map(func(m: Array) -> String: return m[0])
			for part: String in names:
				assert_true(HomeParts.part_of(node, teil, part) != null, "%s: %s" % [teil, part])
		node.free()


func test_things_exist_and_are_no_furniture() -> void:
	for m: Dictionary in HomeRules.catalog().get("moebel", []):
		assert_false(str(m["id"]).begins_with("zb_"), "no thing in the editor: %s" % m["id"])
		for row: Array in HomeGoods.entry(str(m["id"])).get("stuecke", []):
			assert_true(ResourceLoader.exists(HomeGoods.MODEL % row[0]), str(row[0]))


func test_a_door_swings_and_shows_what_is_inside() -> void:
	if not HomeRules.available():
		return
	var teil := "kuehlschrank"
	var node := HomeFurnishing.instantiate_piece(teil)
	HomeGoods.put(node, teil, func(_at: Vector3) -> bool: return false)
	var milk := node.find_child("zb_milch*", true, false) as Node3D
	while milk != null and not milk.has_meta(HomeGoods.INSIDE):
		milk = milk.get_parent() as Node3D
	assert_true(milk != null, "milk in the fridge")
	var door := HomeParts.part_of(node, teil, "tuer_kuehl")
	HomeParts.show(node, teil, {"tuer_kuehl": false, "tuer_gefrier": false})
	assert_almost_eq(door.basis.get_euler().y, 0.0, 0.001, "shut")
	assert_false(milk.visible, "not drawn behind the door")
	HomeParts.show(node, teil, {"tuer_kuehl": true, "tuer_gefrier": false})
	assert_almost_eq(rad_to_deg(door.basis.get_euler().y), -105.0, 0.1, "open")
	assert_true(milk.visible, "seen now")
	node.free()


func test_plates_are_cold_until_switched_on() -> void:
	var teil := "herd_luxus"
	var node := HomeFurnishing.instantiate_piece(teil)
	var plate := HomeParts.part_of(node, teil, "platte_2")
	assert_false(plate.visible, "cold as it stands")
	HomeParts.show(node, teil, {"platte_1": false, "platte_2": true})
	assert_true(plate.visible, "glows")
	assert_false(HomeParts.part_of(node, teil, "platte_1").visible, "the other one stays cold")
	assert_true(node.get_node(HomeParts.HEAT_LIGHT) != null, "warm shine")
	node.free()


func test_the_server_keeps_doors_and_the_light_of_the_room() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	_add(core, "kuehlschrank", "k1")
	assert_eq(str(_press(core, "k1", "tuer_kuehl").get("wirkung", "")), "auf")
	var stand: Dictionary = core.homes_state["eintraege"]["anna"]
	assert_eq(stand["teile"], {"k1": ["tuer_kuehl"]})
	assert_eq(str(_press(core, "k1", "gibtsnicht")["typ"]), GameMessage.FEHLER)
	assert_eq(str(_press(core, HomeLights.DOOR, "licht").get("wirkung", "")), "licht_aus")
	stand = core.homes_state["eintraege"]["anna"]
	assert_false(HomeLights.lit(stand, HomeLights.areas(stand), Vector3.ZERO), "dark")
	assert_eq(str(_press(core, HomeLights.DOOR, "licht").get("wirkung", "")), "licht_an")
	stand = core.homes_state["eintraege"]["anna"]
	assert_true(HomeLights.lit(stand, HomeLights.areas(stand), Vector3.ZERO), "light again")
	core.record("anna").place = {}
	assert_eq(str(_press(core, "k1", "tuer_kuehl")["typ"]), GameMessage.FEHLER, "not from afar")


func test_one_player_per_shower_and_everyone_inside_sees_it() -> void:
	if not HomeRules.available():
		return
	var core := _core()
	core.handle(GameMessage.hello(2, "ben", "Ben"))
	core.record("ben").place = ServerPlace.home_of("anna")
	_add(core, "dusche_kabine", "d1")
	var told := false
	for m: Dictionary in core.handle(HomeMessage.use_part(21, "anna", "anna", "d1", "")):
		if str(m["spieler_id"]) == "ben" and str(m["typ"]) == HomeMessage.WOHNUNG_STAND:
			told = str((m["stand"]["belegt"] as Dictionary).get("d1", "")) == "anna"
	assert_true(told, "Ben sees Anna in the shower")
	var second := core.handle(HomeMessage.use_part(22, "ben", "anna", "d1", ""))
	assert_eq(str(second[0]["typ"]), GameMessage.FEHLER, "taken")
	assert_eq(str(_press(core, "d1", "").get("wirkung", "")), "aufstehen")
	second = core.handle(HomeMessage.use_part(23, "ben", "anna", "d1", ""))
	assert_eq(str(second[0].get("wirkung", "")), "duschen", "free again")


func test_the_view_picks_the_control() -> void:
	if not HomeRules.available():
		return
	var teil := "kuehlschrank"
	var node := HomeFurnishing.instantiate_piece(teil)
	node.set_meta("piece", {"teil": teil})
	var shut := HomeUsePick.options(node, teil, "kuehlschrank", "Snack nehmen")
	assert_eq(shut.size(), 2, "both doors, the snack only behind an open one")
	node.set_meta(HomeParts.SHOWN, {"tuer_kuehl": true, "tuer_gefrier": false})
	var open := HomeUsePick.options(node, teil, "kuehlschrank", "Snack nehmen")
	assert_eq(str(open[0]["text"]), "Snack nehmen")
	assert_eq(open.size(), 3)
	node.free()


func test_baskets_stay_in_behind_a_shut_door() -> void:
	var out := HomeParts.settled({"korb_oben": true, "korb_unten": false, "tuer": false})
	assert_false(bool(out["korb_oben"]), "door shut")
	out = HomeParts.settled({"korb_oben": true, "tuer": true})
	assert_true(bool(out["korb_oben"]), "door open")


func test_the_switch_hangs_on_the_inside_of_the_wall_beside_the_door() -> void:
	var cat := InteriorCatalog.load_file()
	for type: String in ["einzimmer", "loft", "penthouse", "wg_zimmer"]:
		var key := "innen/wohnen/" + type
		var scene := load("res://assets/models/%s.glb" % key) as PackedScene
		var model := InteriorModel.from_scene(key, scene, cat.entry(key))
		var room := InteriorRoom.new()
		room.model = model
		var out := room.door_outward()
		var gap := (HomeLights.on_wall(room, out) - room.door_point()).dot(out)
		assert_true(gap < 0.0 and gap > -0.4, "%s: %.2f m inside of the door" % [type, gap])
		var holder := Node3D.new()
		var switch := HomeLights.hang_switch(room, {}, holder)
		assert_true(switch != null, "%s has a switch" % type)
		if switch != null:
			var way := (switch.position - room.door_point()).dot(Vector3(-out.z, 0.0, out.x))
			assert_true(absf(way) >= HomeLights.FRAME_HALF + 0.06, "%s: beside the frame" % type)
			assert_true(
				model.inside.grow(-0.1).has_point(switch.position), "%s: in the room" % type
			)
			var free := absf(way - WorkshopSpot.side_in(room))
			assert_true(free >= HomeLights.PICTURE_GAP - 0.01, "%s: clear of the car" % type)
		holder.free()
		room.free()


## Every control of every piece can be reached: the view chooses one, R goes round the rest.
func test_every_control_can_be_chosen() -> void:
	if not HomeRules.available():
		return
	for teil: String in HomeRules.parts_table():
		var node := Node3D.new()
		var all := HomeUsePick.options(node, teil, "", "Benutzen")
		var from := Vector3(0.0, 1.4, -HomeUseAim.footprint(teil).y * 0.5 - 0.45)
		var choice := HomeUseChoice.new()
		var seen := {}
		for i: int in all.size():
			seen[str(choice.pick(all, "u1", from, Vector3.BACK)["teil"])] = true
			choice.step()
		assert_eq(seen.size(), all.size(), teil)
		node.free()


func test_looking_away_gives_up_the_chosen_control() -> void:
	var all := [
		{"teil": "ofen", "text": "Ofen an", "at": Vector3(0.0, 0.6, 1.0)},
		{"teil": "tuer", "text": "Tür öffnen", "at": Vector3(0.0, 0.5, 1.0)},
	]
	var from := Vector3(0.0, 1.4, 0.0)
	var choice := HomeUseChoice.new()
	assert_eq(str(choice.pick(all, "h1", from, Vector3.BACK)["teil"]), "ofen")
	assert_true(choice.next_text().contains("Tür öffnen"))
	assert_true(choice.step())
	assert_eq(str(choice.pick(all, "h1", from, Vector3.BACK)["teil"]), "tuer", "stays")
	var aside := Vector3.BACK.rotated(Vector3.UP, 0.6)
	assert_eq(str(choice.pick(all, "h1", from, aside)["teil"]), "ofen", "looked away")


## Switch, car picture and pet notice hang side by side: F is for the one looked at.
func test_f_is_for_what_the_figure_looks_at() -> void:
	var at := Vector3(0.0, 0.0, -1.0)
	var lamp := Vector3(0.0, 1.1, 0.0)
	var picture := [Vector3(1.0, 1.5, 0.0), 1.5]
	assert_false(HomeUseAim.outdone(at, 0.0, lamp, [picture]), "straight at the switch")
	assert_true(HomeUseAim.outdone(at, 0.7, lamp, [picture]), "turned to the picture")
	assert_false(HomeUseAim.outdone(at, 0.7, lamp, [[picture[0], 1.2]]), "out of its reach")
	assert_false(HomeUseAim.outdone(at, 0.7, lamp, []))
