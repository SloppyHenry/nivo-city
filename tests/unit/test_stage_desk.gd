extends "res://tests/unit/test_night_desk.gd"
## Desks for light and sound through the real server ([StageDesk]), what players make of it
## ([StageLink]), the loudspeakers ([HallSound]) and the card ([StageCard]).


static func _dj(core: ServerCore) -> int:
	return _stand(core, "dj", true)


## Lets [param who] take the desk.
static func _take(core: ServerCore, who: String) -> Dictionary:
	var i := _dj(core)
	_go(core, who, i)
	_use(core, who, i)
	return {"haus": _venue(core).id, "platz": i}


static func _wish(
	core: ServerCore, who: String, desk: Dictionary, wish: Dictionary
) -> Array[Dictionary]:
	core.clock.seconds += 1.0
	return core.handle(StageMessage.change(9, who, desk, wish, -1))


static func _link(core: ServerCore, out: Array[Dictionary]) -> StageLink:
	var link := StageLink.new()
	link.venues = ShopDesk.shops_of(core).venues
	link.clock = func() -> float: return core.clock.seconds
	for m: Dictionary in out:
		link.take(GameMessage.decode(GameMessage.encode(m)))
	return link


func test_the_dj_makes_room_and_only_who_stands_there_sets_anything() -> void:
	var core := _core()
	var desk := {"haus": _venue(core).id, "platz": _dj(core)}
	assert_true(_refused(_wish(core, "anna", desk, {"ton": {"bass": 3}})), "nobody at the desk")
	_take(core, "anna")
	_go(core, "ben", _dj(core))
	assert_true(_refused(_wish(core, "ben", desk, {"ton": {"bass": 3}})), "ben only watches")
	var out := _wish(
		core, "anna", desk, {"ton": {"bass": 99.0}, "licht": {"farbe": 2, "hell": 0.5}}
	)
	assert_eq(out.size(), 2, "everybody is told")
	var link := _link(core, out)
	assert_eq(link.sound(desk["haus"])["bass"], 6.0, "limited")
	var light: Dictionary = JSON.parse_string(link.light(desk["haus"]))
	assert_eq([int(light["farbe"]), light["hell"]], [2, 0.5])
	assert_true(_refused(_wish(core, "anna", desk, {"licht": {"flamme": 1}})))


func test_quick_presses_count_but_not_without_end() -> void:
	var core := _core()
	var desk := _take(core, "anna")
	var last: Array[Dictionary] = []
	for i: int in StageDesk.MOST_A_SECOND + 1:
		var wish := {"ton": {"bass": i % 3}}
		last = core.handle(StageMessage.change(9, "anna", desk, wish, -1))
		assert_eq(_refused(last), i == StageDesk.MOST_A_SECOND, str(i))
	assert_false(_refused(_wish(core, "anna", desk, {"licht": {"farbe": 1}})), "a second later")
	last = core.handle(StageMessage.change(9, "anna", desk, {"licht": {"farbe": 2}}, -1))
	assert_true(_refused(last), "the light never switches that fast")


func test_strobe_ends_and_leaving_brings_the_automatic_show_back() -> void:
	var core := _core()
	var desk := _take(core, "anna")
	var link := _link(core, _wish(core, "anna", desk, {"licht": {"strobo": true}}))
	assert_true('"strobo":true' in link.light(desk["haus"]))
	assert_eq(StageDesk.presses(core, desk["haus"], desk["platz"]).size(), 1)
	assert_true(_refused(_wish(core, "anna", desk, {"licht": {"strobo": true}})), "needs a pause")
	core.clock.seconds += 4.0
	assert_true('"strobo":false' in link.light(desk["haus"]))
	link = _link(core, HomeUseDesk.stand_up(core, "anna"))
	assert_eq([link.light(desk["haus"]), link.sound(desk["haus"])], ["", {}])
	assert_true(StageDesk._all(core).is_empty())


func test_who_comes_later_learns_what_is_set() -> void:
	var core := _core()
	var desk := _take(core, "anna")
	_wish(core, "anna", desk, {"ton": {"laut": 0.3}})
	var out := core.handle(NightMessage.use(3, "ben", "", -1))
	assert_true(absf(float(_link(core, out).sound(desk["haus"])["laut"]) - 0.3) < 1e-4)


func test_card_shows_the_controls_of_its_desk() -> void:
	var card := StageCard.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(card)
	card.open(StageDesk.reach("tonpult"), false)
	assert_eq(card._sliders.size(), StageCard.SOUND.size())
	card.open(StageDesk.reach("dj"), true)
	assert_eq(card._sliders.size(), StageCard.SOUND.size() + StageCard.LIGHT.size() + 1)
	card.show_state({"licht": {"szene": "drop", "blackout": true}, "ton": {"bass": -3.0}})
	assert_eq([card.scene_index(), card.is_dark()], [4, true])
	assert_eq(card._sliders["ton/bass"].value, -3.0)
	assert_eq(card._sliders["licht/nebel"].value, 0.5, "automatic")
	var sent: Array = []
	card.changed.connect(func(p: String, k: String, v: Variant) -> void: sent.append([p, k, v]))
	card._sliders["ton/echo"].value_changed.emit(0.5)
	card._colors[3].pressed.emit()
	assert_eq(sent, [["ton", "echo", 0.5], ["licht", "farbe", 2]])
	card.free()


func test_lamps_obey_the_desk_gradually() -> void:
	var rig := LightRig.of(CLUB, 1)
	rig.set_desk('{"blackout":true}')
	assert_eq(rig.show_moment("kevin_macleod_in_ether_vox", 60_000, false, 2), "Blackout")
	assert_false(rig.can_lower())
	rig.free()
