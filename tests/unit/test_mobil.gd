extends "res://tests/test_case.gd"
## Electric car, charging and navigation on the server (docs/concepts/PHASE4_MOBIL.md).

const M := PlayerModeSwitch.Mode
const ID := "lokal"


## An L of two 400 m streets: (0, 0) → (400, 0) → (400, 400).
static func _graph() -> StreetGraph:
	var g := StreetGraph.new()
	g.nodes = [Vector3(0, 0, 0), Vector3(400, 0, 0), Vector3(400, 0, 400)]
	for pair: Array in [[0, 1], [1, 2]]:
		var e := StreetGraph.Edge.new()
		e.a = pair[0]
		e.b = pair[1]
		e.cls = StreetGraph.Class.GRID
		e.points = [g.nodes[pair[0]], g.nodes[pair[1]]]
		g.edges.append(e)
	return g


func _core() -> ServerCore:
	var core := ServerCore.new()
	var house := GlbPlacement.new()
	house.group = "gibts"
	house.model = "nicht"
	house.transform = Transform3D.IDENTITY.scaled(Vector3(2, 2, 2))
	house.footprint = PackedVector2Array([Vector2(20, 20), Vector2(40, 20), Vector2(40, 40)])
	var houses: Array[GlbPlacement] = [house]
	core.mobil = MobilNet.of(_graph(), houses)
	core.handle(GameMessage.hello(1, ID))
	return core


## Moves in steps the movement check accepts; returns everything the server answered.
func _go(core: ServerCore, to: Vector2, mode: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player := core.record(ID)
	var from := player.position if player.has_position else to
	# The check allows about one second of travel per report.
	var step := 20.0 if mode == M.AUTO else 4.0
	var steps := maxi(1, ceili(from.distance_to(to) / step))
	for i: int in range(1, steps + 1):
		core.tick(1.0)
		var at := from.lerp(to, float(i) / steps)
		out.append_array(core.handle(GameMessage.movement(2, ID, at, 0.0, mode)))
	return out


static func _car(core: ServerCore) -> Dictionary:
	for f: Dictionary in core.record(ID).leben.get("fahrzeuge", []):
		if f["typ"] == "eauto":
			return f
	return {}


static func _of(out: Array[Dictionary], type: String) -> Array[Dictionary]:
	return out.filter(func(m: Dictionary) -> bool: return m["typ"] == type)


func test_everyone_has_a_full_car() -> void:
	if not LifeRules.available():
		return
	var car := _car(_core())
	assert_eq(int(car["akku"]), 100)
	assert_eq(int(car["wh"]), 40000)


func test_driving_drains_and_getting_out_parks() -> void:
	if not LifeRules.available():
		return
	var core := _core()
	_go(core, Vector2(0, 0), M.FUSS)
	_go(core, Vector2(0, 0), M.AUTO)
	var out := _go(core, Vector2(400, 0), M.AUTO)
	assert_eq(_of(out, GameMessage.FEHLER).size(), 0, "no jumps")
	assert_true(_of(out, LifeMessage.LEBEN_GEAENDERT).size() >= 2, "booked every 200 m")
	assert_true(absi(int(_car(core)["wh"]) - (40000 - 800)) <= 2, "2 Wh per metre")
	_go(core, Vector2(402, 2), M.FUSS)
	var car := _car(core)
	assert_true(bool(car["abgestellt"]), "parked")
	assert_almost_eq(float(car["x"]), 400.0)


func test_charging_at_a_station_books_and_refunds() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	var station: Dictionary = core.mobil.stations()[0]
	var at := Vector2(float(station["x"]), float(station["z"]))
	var request := MobilMessage.start_charge(5, ID, str(station["id"]))
	var refused := core.handle(request)
	assert_eq(str(refused[0]["typ"]), GameMessage.FEHLER, "car is not there")
	_go(core, at, M.FUSS)
	_go(core, at, M.AUTO)
	_go(core, at + Vector2(1, 0), M.AUTO)
	_go(core, at, M.FUSS)
	var player := core.record(ID)
	player.leben["fahrzeuge"][0]["wh"] = 40000.0
	var full := _of(core.handle(request), GameMessage.FEHLER)
	assert_eq(str(full[0]["text"]), "Der Akku ist schon voll")
	player.leben["fahrzeuge"][0]["wh"] = 20000.0
	var out := core.handle(request)
	assert_eq(str(out[0]["typ"]), LifeMessage.LEBEN_GEAENDERT)
	assert_eq(player.wallet.cash, 200 - 12)
	assert_true(player.leben.has("ladung"))
	var back := core.handle(MobilMessage.simple(MobilMessage.LADEN_BEENDEN, 6, ID))
	assert_eq(_of(back, GameMessage.GELD_GEAENDERT).size(), 1, "refund")
	assert_false(player.leben.has("ladung"))
	assert_true(player.wallet.cash >= 200 - 12, "nothing charged in no time")


func test_station_serves_one_car_and_the_others_hear_of_it() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	core.handle(GameMessage.hello(2, "gast", "Besuch"))
	var station: Dictionary = core.mobil.stations()[0]
	for id: String in [ID, "gast"]:
		var car: Dictionary = core.record(id).leben["fahrzeuge"][0]
		car.merge({"abgestellt": true, "x": station["x"], "z": station["z"], "wh": 20000}, true)
	core.tick(0.1)
	core.handle(MobilMessage.start_charge(5, "gast", str(station["id"])))
	var told := core.tick(0.1).filter(
		func(m: Dictionary) -> bool: return m["typ"] == GameMessage.PROFIL and m["id"] == "gast"
	)
	assert_eq(str(told[-1]["geparkt"]["laedt"]), str(station["id"]), "the others see it")
	assert_eq(GameMessage.problem(told[-1]), "")
	var out := core.handle(MobilMessage.start_charge(6, ID, str(station["id"])))
	assert_eq(str(out[0].get("text", "")), MobilDesk.TAKEN_TEXT)
	core.handle(MobilMessage.simple(MobilMessage.LADEN_BEENDEN, 7, "gast"))
	out = core.handle(MobilMessage.start_charge(8, ID, str(station["id"])))
	assert_eq(str(out[0]["typ"]), LifeMessage.LEBEN_GEAENDERT, "free again")


func test_route_goes_to_the_goal_and_ends_there() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	_go(core, Vector2(10, 0), M.FUSS)
	var out := core.handle(MobilMessage.goal(7, ID, 400, 380, "Ecke"))
	assert_eq(str(out[0]["typ"]), MobilMessage.NAVI_ROUTE)
	var navi: Dictionary = out[0]["navi"]
	assert_eq(int(navi["meter"]), 770)
	assert_eq(str(navi["ziel"]["name"]), "Ecke")
	assert_eq(GameMessage.problem(out[0]), "")
	var walk := _go(core, Vector2(400, 375), M.FUSS)
	assert_eq(_of(walk, GameMessage.FEHLER).size(), 0, "no jumps")
	var arrived := _of(walk, MobilMessage.NAVI_ROUTE)
	assert_eq(int(arrived[-1]["navi"].get("angekommen", 0)), 1)
	assert_true(core.record(ID).navi.is_empty())


func test_running_route_is_in_the_state_for_late_joiners() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	_go(core, Vector2(10, 0), M.FUSS)
	core.handle(MobilMessage.goal(7, ID, 400, 380, "Ecke"))
	var state := core.state_of(ID)
	assert_eq(int(state["navi"]["meter"]), 770)
	assert_true((state["navi"]["schritte"] as Array).size() >= 2, "turn steps travel along")
	assert_true(int(state["navi"]["sekunden"]) > 0)
	# A game that connects later takes it from the snapshot ...
	var late := ClientState.new()
	late.player_id = ID
	late.apply(GameMessage.state(ID, state))
	assert_eq(int(late.navi["meter"]), 770)
	# ... and a cleared route clears it there too.
	core.handle({"typ": MobilMessage.NAVI_ZIEL, "anfrage_id": 8, "spieler_id": ID, "loeschen": 1})
	late.apply(GameMessage.state(ID, core.state_of(ID)))
	assert_true(late.navi.is_empty())


func test_route_follows_a_detour() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	_go(core, Vector2(10, 0), M.FUSS)
	core.handle(MobilMessage.goal(7, ID, 400, 380))
	var again := _of(_go(core, Vector2(10, 80), M.FUSS), MobilMessage.NAVI_ROUTE)
	assert_true(again.size() >= 1, "new route when off it")


func test_city_plan_and_place_are_private_answers() -> void:
	if not MobilNet.available():
		return
	var core := _core()
	var plan := core.handle(MobilMessage.simple(MobilMessage.STADTPLAN_HOLEN, 3, ID))
	assert_eq(str(plan[0]["typ"]), MobilMessage.STADTPLAN)
	assert_eq((plan[0]["plan"]["strassen"] as Array).size(), 2)
	assert_eq((plan[0]["plan"]["saeulen"] as Array).size(), 2)
	assert_eq(int(plan[0]["plan"]["tarif"]["akku_wh"]), 40000)
	assert_eq(GameMessage.problem(plan[0]), "")
	assert_true(MobilMessage.STADTPLAN in MobilMessage.PRIVATE)
	assert_eq(int(plan[0]["plan"]["gebaeude_teile"]), 1)
	var houses := core.handle(MobilMessage.buildings(4, ID, 0))
	assert_eq(str(houses[0]["typ"]), MobilMessage.GEBAEUDE)
	assert_eq((houses[0]["teil"]["gebaeude"] as Array).size(), 1)
	assert_eq(int(houses[0]["teil"]["gebaeude"][0]["h"]), 20)
	assert_eq(GameMessage.problem(houses[0]), "")


func test_without_streets_only_stopping_works() -> void:
	var core := ServerCore.new()
	core.handle(GameMessage.hello(1, ID))
	var out := core.handle(MobilMessage.simple(MobilMessage.STADTPLAN_HOLEN, 3, ID))
	assert_eq(str(out[0]["typ"]), GameMessage.FEHLER)


func test_empty_battery_limits_the_car() -> void:
	var state := ClientState.new()
	assert_almost_eq(state.car_limit(), CarPhysics.MAX_SPEED)
	state.life = {"fahrzeuge": [{"typ": "eauto", "wh": 0, "akku": 0}]}
	assert_almost_eq(state.car_limit(), CarPhysics.RESERVE_SPEED)
	var physics := CarPhysics.new()
	physics.limit = CarPhysics.RESERVE_SPEED
	for i: int in 100:
		physics.step(0.05, 1.0, 0.0, false)
	assert_almost_eq(physics.speed, CarPhysics.RESERVE_SPEED)


func test_band_follows_the_route() -> void:
	var mesh := MobilView.band([[0, 0], [20, 0]], null)
	assert_eq(mesh.surface_get_array_len(0), 5 * 6)


func test_map_shows_paths_but_routes_on_car_roads() -> void:
	if not MobilNet.available():
		return
	var plan := StreetPlanData.new()
	var path := StreetPlanData.Poly.new()
	path.cls = StreetGraph.Class.FOOTPATH
	path.points = [Vector3(0, 0, 50), Vector3(400, 0, 50)]
	plan.roads.append(path)
	var net := MobilNet.of(_graph(), [], plan)
	var classes := []
	for s: Dictionary in net.plan()["strassen"]:
		classes.append(int(s["k"]))
	assert_true(classes.has(StreetGraph.Class.FOOTPATH), "the footpath is on the map")
	assert_eq(classes.size(), 3)
	# Routing still only uses the two car roads.
	assert_eq(int(net.route(Vector2(10, 0), Vector2(400, 380))["meter"]), 770)


func test_own_maps_measure_unknown_models() -> void:
	if not MobilNet.available():
		return
	assert_true(MobilNet.known_height("wolkenkratzer/wk_nadel"))
	assert_false(MobilNet.known_height("eigene/karte"))
	assert_true(is_nan(ModelHeights.of("gibts/nicht")), "missing models stay unmeasured")
	# Any model on disk can be measured, so a new map needs no table entry.
	var height := ModelHeights.measure("wolkenkratzer/wk_nadel")
	assert_true(height > 300.0, "measured %s" % height)
