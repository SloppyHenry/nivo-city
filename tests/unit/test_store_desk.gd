extends "res://tests/test_case.gd"
## Shopping without a menu on the server: from the shelf over the basket to the till, for two
## players at once, and the alarm at the door. Also what the player aims at and reads.

const NOW := 1_800_000_000
const CITY: Array[String] = [
	"stadtbauten/supermarkt", "laeden/kleidung_billig", "laeden/elektronik", "altstadt/haus_baecker"
]

var _core: ServerCore
var _map: ShopMap
var _now := NOW


func before_each() -> void:
	_now = NOW
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return _now
	_core.clock.seconds = 0.0
	for i: int in 2:
		_core.handle(GameMessage.hello(1 + i, ["anna", "ben"][i], ["Anna", "Ben"][i]))
	_map = ShopMap.of(_city())
	ShopDesk.share(_core, _map)


static func _city() -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for i: int in CITY.size():
		var b := GlbPlacement.new()
		b.group = CITY[i].get_slice("/", 0)
		b.model = CITY[i].get_slice("/", 1)
		# Turned, so positions really go through the frame of the house.
		b.transform = Transform3D(Basis(Vector3.UP, i * PI * 0.5), Vector3(200.0 * i, 0.0, 30.0))
		b.footprint = PackedVector2Array([Vector2.ZERO, Vector2.ONE, Vector2.DOWN])
		out.append(b)
	return out


## Shop id and plan of the first walk-in shop of a kind with the form [param form].
func _shop(form: String) -> Dictionary:
	for site: Dictionary in _map.sites:
		var id := str(site["id"])
		var kind := ShopRules.kind(str(site["art"]))
		if str(kind.get("form", "")) == form and StoreRules.walkable(_map.model_of(id), kind):
			return {"id": id, "kind": kind, "plan": StoreRules.plan(_map.model_of(id), kind["id"])}
	return {}


func _go(who: String, shop: String, x: float, z: float) -> void:
	var at := _map.frame_of(shop) * Vector3(x, 0, z)
	_core.record(who).move_to(Vector2(at.x, at.z), 0.0, 0, 0.0)


func _act(who: String, shop: String, action: String, target := -1, ware := "") -> Dictionary:
	var out := _core.handle(StoreMessage.act(9, who, shop, action, target, ware))
	for m: Dictionary in out:
		assert_eq(GameMessage.problem(m), "")
	return out[-1] if not out.is_empty() else {}


## Walks to compartment [param i] and takes a piece.
func _take(who: String, s: Dictionary, i: int) -> Dictionary:
	var f: Dictionary = s["plan"]["faecher"][i]
	_go(who, s["id"], float(f["x"]), float(f["z"]))
	return _act(who, s["id"], "nehmen", i)


func _ready_to_run() -> bool:
	return StoreRules.available() and LifeRules.available()


func test_from_the_shelf_to_the_till() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	assert_false(s.is_empty(), "ein Laden mit Regalen")
	var anna := _core.record("anna")
	var cash := anna.wallet.cash
	var state := _take("anna", s, 0)
	assert_eq(str(state["typ"]), StoreMessage.LADEN_STAND)
	assert_eq(state["stand"]["fehlt"], [[0.0, 1.0]], "eins fehlt im Regal")
	assert_eq(anna.wallet.cash, cash, "noch nichts bezahlt")
	var early := _act("anna", s["id"], "bezahlen")
	assert_eq(str(early["typ"]), GameMessage.FEHLER, "nicht ohne Kasse")
	var till: Dictionary = s["plan"]["kassen"][0]
	_go("anna", s["id"], float(till["kunde"][0]), float(till["kunde"][1]))
	_act("anna", s["id"], "auflegen", 0)
	var out := _core.handle(StoreMessage.act(10, "anna", s["id"], "bezahlen"))
	var paid := out.filter(
		func(m: Dictionary) -> bool: return m["typ"] == StoreMessage.LADEN_EREIGNIS
	)
	assert_eq(str(paid[0]["was"]), StoreMessage.PAID)
	var id := str(s["plan"]["faecher"][0]["ware"])
	var is_it := func(w: Dictionary) -> bool: return w["id"] == id
	var ware: Dictionary = (s["kind"]["sortiment"] as Array).filter(is_it)[0]
	assert_eq(anna.wallet.cash, cash - int(ware["preis"]), "der Preis am Regal")
	assert_eq(str((anna.leben["inventar"] as Array)[0]["id"]), str(ware["id"]))


func test_two_players_never_get_the_same_piece() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	var count := int(s["plan"]["faecher"][0]["platz"])
	var got := 0
	var refused := 0
	for k: int in count + 2:
		var who: String = ["anna", "ben"][k % 2]
		var m := _take(who, s, 0)
		if str(m["typ"]) == GameMessage.FEHLER:
			refused += 1
		else:
			got += 1
	assert_true(got <= count, "nicht mehr als im Regal stand")
	assert_true(refused >= 2, "der Rest wird abgelehnt")


func test_the_alarm_puts_everything_back() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	_take("anna", s, 0)
	var cash := _core.record("anna").wallet.cash
	var door: Array = s["plan"]["tuer"]
	_go("anna", s["id"], float(door[0]), float(door[1]) - 3.0)
	_go("ben", s["id"], float(door[0]) + 2.0, float(door[1]) - 3.0)
	var out := StoreDesk.tick(_core, 1.0)
	var alarm := out.filter(
		func(m: Dictionary) -> bool: return m.get("was", "") == StoreMessage.ALARM
	)
	assert_eq(alarm.size(), 2, "alle in der Nähe hören es")
	assert_eq(_act("anna", s["id"], "ansehen")["stand"], {"fehlt": [], "kunden": {}})
	assert_eq(_core.record("anna").wallet.cash, cash, "keine Strafe")


func test_whoever_leaves_the_server_leaves_the_goods() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	_take("anna", s, 0)
	_core.leave("anna")
	StoreDesk.tick(_core, 1.0)
	assert_eq(_act("ben", s["id"], "ansehen")["stand"], {"fehlt": [], "kunden": {}})


func test_walk_in_shops_have_no_menu_any_more() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	var site := _map.site(s["id"])
	_core.record("anna").move_to(Vector2(float(site["x"]), float(site["z"])), 0.0, 0, 0.0)
	var ware := str(s["kind"]["sortiment"][0]["id"])
	var out := _core.handle(ShopMessage.buy(3, "anna", s["id"], ware, 1))
	assert_eq(str(out[-1]["typ"]), GameMessage.FEHLER)


func test_devices_are_delivered_into_the_storage() -> void:
	if not _ready_to_run():
		return
	var s := _shop("elektro")
	if s.is_empty():
		return
	var at := -1
	for i: int in (s["plan"]["faecher"] as Array).size():
		if at < 0 and str(s["plan"]["faecher"][i]["art"]) == StoreGoods.SHOW:
			at = i
	assert_true(at >= 0, "ein Vorführgerät")
	var anna := _core.record("anna")
	anna.wallet.cash = 5000
	_take("anna", s, at)
	var till: Dictionary = s["plan"]["kassen"][0]
	_go("anna", s["id"], float(till["kunde"][0]), float(till["kunde"][1]))
	_act("anna", s["id"], "auflegen", 0)
	var out := _core.handle(StoreMessage.act(10, "anna", s["id"], "bezahlen"))
	var home := out.filter(
		func(m: Dictionary) -> bool: return m["typ"] == HomeMessage.WOHNUNG_STAND
	)
	assert_eq(home.size(), 1, "ins Möbellager geliefert")
	assert_true(anna.wallet.cash < 5000, "bezahlt")


func test_the_view_says_what_can_be_done() -> void:
	if not _ready_to_run():
		return
	var s := _shop("regal")
	var v := StoreView.create(s["id"], _map.model_of(s["id"]), s["kind"])
	var none := {"art": StoreAim.SHELF, "i": 0}
	assert_eq(StoreTexts.action(v, none, "anna", {}), "nehmen")
	var words := StoreTexts.tag(v, none, "anna", {})
	assert_false(words[0].is_empty() or words[1].is_empty(), "Name und Preis stehen am Fach")
	assert_eq(StoreTexts.basket(v, "anna"), "")
	var c := {"korb": "", "stuecke": [[0.0, false]], "kasse": -1.0, "kabine": -1.0}
	v.customers = {"anna": c}
	var till := {"art": StoreAim.TILL, "i": 0}
	assert_eq(StoreTexts.action(v, till, "anna", {}), "auflegen")
	assert_true(StoreTexts.back_verb(v, none, "anna").ends_with("zurücklegen"))
	c["kasse"] = 0.0
	assert_eq(StoreTexts.action(v, till, "anna", {}), "scannen")
	c["stuecke"] = [[0.0, true]]
	assert_eq(StoreTexts.action(v, till, "anna", {}), "bezahlen")
	assert_true(StoreTexts.basket(v, "anna").contains("1 Teil "))
	v.free()


func test_keys_for_keyboard_mouse_and_pad() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_eq(StoreKeys.of(click), StoreKeys.Act.TAKE)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_LEFT
	pad.pressed = true
	assert_eq(StoreKeys.of(pad), StoreKeys.Act.STEP)
	assert_eq(StoreKeys.step(pad), Vector2i.LEFT)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	key.pressed = true
	assert_eq(StoreKeys.of(key), StoreKeys.Act.BACK)


## With goods in hand the till wins over the goods on the wall behind it, wherever one looks.
func test_goods_behind_the_till_are_not_in_the_way() -> void:
	if not _ready_to_run():
		return
	for named: String in ["blumenladen=blumen", "weinhandlung=wein", "obstladen=obst"]:
		var v := StoreView.create("x", "laeden/" + named, ShopRules.kind(named.get_slice("=", 1)))
		(Engine.get_main_loop() as SceneTree).root.add_child(v)
		var till: Dictionary = v.plan["kassen"][0]
		var y := float(v.plan["boden"])
		var feet := Vector3(float(till["kunde"][0]), y, float(till["kunde"][1]))
		var eye := feet + Vector3(0.9, 2.3, -1.1)
		for up: float in [0.6, 0.75, 0.9, 1.15]:
			var dir := Vector3(float(till["x"]), y + up, float(till["z"])) - eye
			assert_eq(StoreAim.pick(v, feet, eye, dir, true).get("art", ""), StoreAim.TILL, named)
		v.free()
