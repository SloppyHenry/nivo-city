extends "res://tests/test_case.gd"
## Seats and windows of the trains over the network, and what the screens are painted from.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	MetroLayout.forget()
	MetroCabin.forget()


func _core() -> ServerCore:
	assert_false(Maps.use().is_empty(), "; ".join(MapStore.last_errors))
	var core := ServerCore.new()
	for id: String in ["anna", "berta"]:
		core.handle(GameMessage.hello(1, id))
		var p := core.record(id)
		p.connected = true
		p.has_position = true
		p.place = MetroPlace.in_train(1, 0, 1, Vector3(0.45, 0.95, -2.4))
	return core


func _usable(at: Vector3, others: PackedInt32Array, seated: bool) -> PackedInt32Array:
	return ClassDB.class_call_static(MetroCabin.NATIVE, &"usable", 1, 3, at, others, seated)


func test_everybody_sees_the_same_window_and_seat() -> void:
	var core := _core()
	var at := MetroPlace.spot(core.record("anna").place)
	var seat := _usable(at, PackedInt32Array(), false)
	assert_eq(seat[0], MetroMessage.SEAT)
	var out := MetroDesk.answer(
		core, MetroMessage.use(2, "anna", seat[0], seat[1]), core.record("anna")
	)
	assert_eq(out.map(func(m: Dictionary) -> String: return m["spieler_id"]), ["anna", "berta"])
	for msg: Dictionary in out:
		assert_eq(GameMessage.problem(msg), "", str(msg))
	MetroCabin.take(JSON.parse_string(JSON.stringify(out[1])))
	assert_eq(MetroCabin.seat_of(1, 0, "anna"), [1, seat[1]])
	assert_eq(MetroCabin.taken(1, 0, 1, "berta"), PackedInt32Array([seat[1]]))
	var no := MetroDesk.answer(
		core, MetroMessage.use(3, "berta", seat[0], seat[1]), core.record("berta")
	)
	assert_eq(str(no[0]["typ"]), GameMessage.FEHLER)
	var window := _usable(at, PackedInt32Array(), true)
	assert_eq(window[0], MetroMessage.SASH)
	out = MetroDesk.answer(
		core, MetroMessage.use(4, "berta", window[0], window[1]), core.record("berta")
	)
	MetroCabin.take(JSON.parse_string(JSON.stringify(out[0])))
	assert_eq(MetroCabin.mask(1, 0, 1), 1 << window[1])
	assert_eq(MetroCabin.mask(1, 0, 2), 0)
	# Somebody who comes later hears of both.
	var late := MetroDesk.answer(core, MetroMessage.ask(5, "berta"), core.record("berta"))
	MetroCabin.forget()
	MetroCabin.take(late[0])
	assert_eq(MetroCabin.mask(1, 0, 1), 1 << window[1])
	assert_eq(MetroCabin.seat_of(1, 0, "anna").size(), 2)


func test_a_seat_is_free_when_its_owner_is_gone() -> void:
	var core := _core()
	var seat := _usable(MetroPlace.spot(core.record("anna").place), PackedInt32Array(), false)
	MetroDesk.answer(core, MetroMessage.use(2, "anna", seat[0], seat[1]), core.record("anna"))
	assert_eq(MetroDesk.tick(core, 1.0), [] as Array[Dictionary])
	core.record("anna").place = {}
	var out := MetroDesk.tick(core, 1.0)
	assert_eq(out.size(), 2)
	assert_eq(out[0]["zuege"][0]["sitze"], [])
	var no := MetroDesk.answer(
		core, MetroMessage.use(3, "anna", seat[0], seat[1]), core.record("anna")
	)
	assert_eq(str(no[0]["typ"]), GameMessage.FEHLER, "only in a train")


func test_board_names_the_stops_of_the_line() -> void:
	var layout := MetroLayout.of(Maps.make())
	var line := layout.lines[0]
	assert_eq(line.kind, "stadtbahn", "maps without a kind get the standard train")
	var board: PackedInt32Array = line.native.call(&"board", line.id, 0, 5.0)
	assert_eq(board.size(), MetroSigns.HEAD + line.stops.size())
	assert_eq(Array(board.slice(MetroSigns.HEAD)), Array(line.stops))


func test_all_kinds_have_all_parts() -> void:
	for kind: String in MetroStock.KINDS:
		for car: String in [MetroStock.END, MetroStock.MIDDLE]:
			for part: String in [
				MetroStock.NEAR,
				MetroStock.SMALL,
				MetroStock.GRIPS,
				MetroStock.FAR,
				MetroStock.WALLS
			]:
				assert_true(
					MetroStock.mesh(kind, car, part) != null, "%s %s %s" % [kind, car, part]
				)


func test_who_walks_on_is_not_seen_jumping() -> void:
	var a := MetroPlace.in_train(1, 0, 1, Vector3.ZERO)
	assert_eq(MetroPlace.cars_between(a, MetroPlace.in_train(1, 0, 2, Vector3.ZERO)), 1)
	assert_eq(MetroPlace.cars_between(a, MetroPlace.in_train(1, 1, 2, Vector3.ZERO)), 0)
	assert_eq(MetroPlace.cars_between({}, a), 0)
