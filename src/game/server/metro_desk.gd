class_name MetroDesk
extends RefCounted
## Server counter for seats and windows in the trains: the same for all players. The rules are
## in Rust (`MetroCabins`, metro/cabin.rs); nothing of it is saved.

const NATIVE := &"MetroCabins"
const ERR_METRO := "ubahn"
const META := &"metro_cabins"
const PLACE_TEXT := "Steig zuerst in einen Zug"
## So often passengers who left their seat are noticed (s).
const STEP := 0.5


static func handles(type: String) -> bool:
	return type in MetroMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not ClassDB.class_exists(NATIVE):
		return [GameMessage.error(ERR_METRO, LifeDesk.UNAVAILABLE_TEXT, msg)]
	var cabins := _cabins(core)
	if str(msg["typ"]) == MetroMessage.UBAHN_HOLEN:
		return [MetroMessage.state(player.id, _trains(cabins, true), true)]
	if int(msg["art"]) == MetroMessage.UP:
		cabins.call(&"leave", player.id)
		return _news(core, cabins)
	var line := _line_of(player)
	if line == null:
		return [GameMessage.error(ERR_METRO, PLACE_TEXT, msg)]
	var id := MetroPlace.numbers(player.place)
	var car := int(player.place["stock"])
	var at := MetroPlace.spot(player.place)
	var no: String = cabins.call(
		&"use_it", player.id, id.x, id.y, car, line.cars, at, int(msg["art"]), int(msg["nummer"])
	)
	if not no.is_empty():
		return [GameMessage.error(ERR_METRO, no, msg)]
	return _news(core, cabins)


## Frees the seats of players who are gone.
static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	if not core.has_meta(META):
		return []
	var cabins := _cabins(core)
	var since := float(cabins.get_meta(&"since", 0.0)) + delta
	cabins.set_meta(&"since", since if since < STEP else 0.0)
	if since < STEP:
		return []
	for who: String in cabins.call(&"sitting") as PackedStringArray:
		var player := core.record(who)
		var line := _line_of(player) if player != null and player.connected else null
		if line == null:
			cabins.call(&"leave", who)
			continue
		var id := MetroPlace.numbers(player.place)
		var at := MetroPlace.spot(player.place)
		cabins.call(&"settle", who, id.x, id.y, int(player.place["stock"]), line.cars, at)
	return _news(core, cabins)


static func _cabins(core: ServerCore) -> RefCounted:
	if not core.has_meta(META):
		core.set_meta(META, ClassDB.instantiate(NATIVE))
	return core.get_meta(META)


## Line of the train [param player] is in, null outside.
static func _line_of(player: PlayerRecord) -> MetroLayout.Line:
	var layout := MetroLayout.active() if MetroPlace.is_train(player.place) else null
	if layout == null:
		return null
	var id := MetroPlace.numbers(player.place)
	for line: MetroLayout.Line in layout.lines:
		if line.id == id.x and id.y >= 0 and id.y < line.trains:
			return line
	return null


## What changed, for everybody.
static func _news(core: ServerCore, cabins: RefCounted) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var trains := _trains(cabins, false)
	if trains.is_empty():
		return out
	for p: PlayerRecord in core.online():
		out.append(MetroMessage.state(p.id, trains, false))
	return out


static func _trains(cabins: RefCounted, all: bool) -> Array:
	var out: Array = []
	var ids: PackedInt32Array = cabins.call(&"trains", all)
	for i: int in range(0, ids.size(), 2):
		var windows: PackedInt32Array = cabins.call(&"windows", ids[i], ids[i + 1])
		var people: Array = cabins.call(&"people", ids[i], ids[i + 1])
		out.append(
			{
				"linie": ids[i],
				"zug": ids[i + 1],
				"fenster": Array(windows),
				"sitze": people.map(func(p: Array) -> Array: return p.duplicate()),
			}
		)
	return out
