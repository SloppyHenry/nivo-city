extends "res://tests/test_case.gd"
## Locked doors ([DoorDesk], [DoorLocks]): off by default, whole houses and the floors above a
## shop are private, the server refuses to walk in, an opened door lets in and gives no rights.

const NOW := 1_800_000_000
const HOME := "altstadt/haus_schmal"
const SHOP := "altstadt/haus_hoch"


static func _core(on := true) -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return NOW
	core.local_free_jumps = true
	for p: String in [GameMessage.LOCAL_PLAYER, "anna"]:
		core.handle(GameMessage.hello(1, p, p.capitalize()))
	DoorDesk.set_on(core, on)
	return core


## Address of a house of [param model] whose NPC owner sells it, or lives there and does not.
static func _house(model: String, for_sale: bool) -> String:
	for x: int in 300:
		var address := FlatDoors.address("%s@%d,0" % [model, x], 0, FlatDoors.house_levels(model))
		if bool(FlatInfo.of(address, {}, "")["zu_verkaufen"]) == for_sale:
			return address
	return ""


static func _walk(core: ServerCore, address: String, floor_index: int) -> String:
	var me := core.record(GameMessage.LOCAL_PLAYER)
	var place := {"gebaeude": address.get_slice("#", 0), "stock": floor_index}
	return DoorDesk.refusal(core, me, {"ort": place})


static func _state(core: ServerCore, address: String) -> Dictionary:
	var house := address.get_slice("#", 0)
	return core.handle(HomeMessage.house(5, GameMessage.LOCAL_PLAYER, house))[0]


func test_off_by_default_nothing_changes() -> void:
	var core := ServerCore.new()
	assert_false(DoorDesk.is_on(core))
	core = _core(false)
	var address := _house(HOME, false)
	assert_false(_state(core, address).has("schloss"), "no word about locks")
	assert_eq(_walk(core, address, 0), "")
	DoorDesk.apply_admin(core, {"schloesser": "ja"})
	assert_false(DoorDesk.is_on(core), "only a real true switches them on")
	DoorDesk.apply_admin(core, {"schloesser": true})
	assert_true(DoorDesk.is_on(core))


func test_a_home_is_locked_unless_for_sale() -> void:
	var core := _core()
	var shut := _house(HOME, false)
	assert_eq(_state(core, shut)["schloss"]["zu"], [shut])
	assert_eq(GameMessage.problem(_state(core, shut)), "")
	assert_eq(_walk(core, shut, 0), DoorDesk.LOCKED_TEXT)
	assert_eq(_state(core, _house(HOME, true))["schloss"]["zu"], [])
	assert_eq(_walk(core, _house(HOME, true), 0), "", "viewing")


func test_the_server_sends_who_walks_through_a_locked_door_back() -> void:
	var core := _core()
	var address := _house(HOME, false)
	var place := {"gebaeude": address.get_slice("#", 0), "stock": 0}
	var me := GameMessage.LOCAL_PLAYER
	core.handle(GameMessage.movement(2, me, Vector2(5, 5), 0.0, PlayerModeSwitch.Mode.FUSS))
	var msg := GameMessage.movement(3, me, Vector2(6, 5), 0.0, PlayerModeSwitch.Mode.FUSS)
	msg["ort"] = place
	assert_eq(str(core.handle(msg)[0]["code"]), ServerCore.ERR_MOVEMENT)
	assert_true(DoorDesk.open(core, address, me, 60))
	core.handle(msg)
	assert_eq(core.record(me).place, place, "let in")
	DoorDesk.restore(core, {})
	assert_eq(_walk(core, address, 2), "", "who is inside may stay")


func test_the_shop_is_open_the_floors_above_are_not() -> void:
	var core := _core()
	var address := _house(SHOP, false)
	assert_eq(_walk(core, address, 0), "")
	assert_eq(_walk(core, address, 1), DoorDesk.LOCKED_TEXT)
	core.record(GameMessage.LOCAL_PLAYER).place = {
		"gebaeude": address.get_slice("#", 0), "stock": 0
	}
	assert_eq(_walk(core, address, 1), DoorDesk.LOCKED_TEXT, "not from the shop either")


func test_the_owner_comes_in_and_others_do_not() -> void:
	var core := _core()
	var address := _house(HOME, true)
	core.record("anna").leben["eigentum"] = [{"adresse": address, "stand": "selbst"}]
	assert_eq(_walk(core, address, 0), DoorDesk.LOCKED_TEXT)
	assert_eq(DoorDesk.verdict(core, core.record("anna"), address)["grund"], "eigen")
	core.handle(HomeMessage.visit(4, "anna", "recht", {"wert": "alle"}))
	assert_eq(_walk(core, address, 0), "", "the right to visit counts")


func test_a_tenant_keeps_the_landlord_out() -> void:
	var core := _core()
	var address := _house(HOME, true)
	var mine := {"adresse": address, "stand": "vermietet"}
	core.record(GameMessage.LOCAL_PLAYER).leben["eigentum"] = [mine]
	assert_eq(_walk(core, address, 0), DoorDesk.LOCKED_TEXT)
	mine["stand"] = "leer"
	assert_eq(_walk(core, address, 0), "")


func test_a_broken_lock_gives_no_rights_and_is_saved() -> void:
	var core := _core()
	var address := _house(HOME, true)
	core.record("anna").leben["eigentum"] = [{"adresse": address, "stand": "selbst"}]
	assert_true(DoorDesk.open(core, address, "", 60))
	var other := _core()
	WorldStore.apply(other, JSON.parse_string(JSON.stringify(WorldStore.capture(core))))
	var me := other.record(GameMessage.LOCAL_PLAYER)
	assert_eq(DoorDesk.verdict(other, me, address)["grund"], "aufgebrochen")
	assert_eq(FlatDesk.owner_of(other, address), "anna")
	var sale := HomeMessage.flat_action(6, me.id, "verkaufen", address)
	assert_eq(str(other.handle(sale)[0]["typ"]), GameMessage.FEHLER)
	assert_false(DoorDesk.open(core, "irgendwo", "", 60))


func test_the_game_asks_the_lock_at_an_apartment_door() -> void:
	var locks := DoorLocks.new()
	var address := "hochhaeuser/artdeco@1,2#3.1"
	var info := {"adresse": address, "wer": FlatInfo.NPC, "zu_verkaufen": true}
	assert_false(locks.mark(info).has("schloss"))
	assert_true(FlatInfo.can_enter(info))
	locks.take("hochhaeuser/artdeco@1,2", {"zu": [address], "bis": 0})
	assert_false(FlatInfo.can_enter(locks.mark(info)))
	assert_true(FlatInfo.hint(info, "3.1", false, NOW)[0].contains(DoorLocks.text()))
	locks.take("hochhaeuser/artdeco@1,2", {"zu": [], "bis": 0})
	assert_true(FlatInfo.can_enter(locks.mark(info)))
	locks.take("hochhaeuser/artdeco@1,2", {})
	info.erase("schloss")
	assert_false(locks.mark(info).has("schloss"), "the server switched them off")
	locks.free()


func test_every_open_house_has_a_door_to_lock() -> void:
	for model: String in HouseDoors.open_models():
		if HouseKind.of(model) != HouseKind.SHOP:
			var leaves := EntranceDoors.parts(model)
			assert_false(leaves.is_empty(), "street door of " + model)
			continue
		var scene := (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
		var stairs := scene.find_children("*" + DoorLocks.STAIRS, "MeshInstance3D", true, false)
		assert_eq(stairs.size(), 1, "door to the stairs of " + model)
		scene.free()
