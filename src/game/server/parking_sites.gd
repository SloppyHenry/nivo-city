class_name ParkingSites
extends RefCounted
## The parking sites of one server: Rust state (`ParkingNative`, `parking/`) plus what the
## server has to remember about the players' cars. Made by [method of], kept in memory; what
## outlives a restart is in [method save].

const NATIVE := &"ParkingNative"
const META := &"parkanlagen"
const OWN := "own:"
const LENT := "lent:"
## A vehicle whose size nobody named: length, width, height (m).
const CAR_SIZE := Vector3(4.7, 2.0, 1.6)
const MAX_SIZE := Vector3(30.0, 5.0, 6.0)

var native: RefCounted
## Sites on the map; without any the desk does nothing.
var count: int = 0
## Size of each vehicle by its id, from the button at the entrance.
var sizes: Dictionary[String, Vector3] = {}
## Where each player's own car stood when last looked at; Vector2.INF while it is driven.
var stood: Dictionary[String, Vector2] = {}
## Height at which each vehicle was last driven (NAN = unknown).
var heights: Dictionary[String, float] = {}
## Players at the wheel near a site.
var driving: Dictionary[String, String] = {}


## The sites of [param core]; null without the library.
static func of(core: ServerCore) -> ParkingSites:
	if core.has_meta(META):
		return core.get_meta(META)
	if not ClassDB.class_exists(NATIVE):
		return null
	var out := ParkingSites.new()
	out.native = ClassDB.instantiate(NATIVE)
	core.set_meta(META, out)
	return out


static func known(p: GlbPlacement) -> bool:
	return ClassDB.class_call_static(NATIVE, &"known", "%s/%s" % [p.group, p.model])


## Takes over the sites among [param placements].
func place(placements: Array[GlbPlacement]) -> void:
	var list: Array[Dictionary] = []
	for p: GlbPlacement in placements:
		if known(p):
			list.append(entry("%s/%s" % [p.group, p.model], p.transform))
	place_raw(list)


## Like [method place] with ready entries (tests, sites with their own bays).
func place_raw(list: Array[Dictionary]) -> void:
	count = native.call(&"set_sites", JSON.stringify(list))


static func entry(model: String, xf: Transform3D) -> Dictionary:
	var x := xf.basis.x
	var z := xf.basis.z
	var o := xf.origin
	return {"modell": model, "x": [x.x, x.y, x.z], "z": [z.x, z.y, z.z], "o": [o.x, o.y, o.z]}


func size_of(car: String) -> Vector3:
	return sizes.get(car, CAR_SIZE)


func height_of(car: String) -> float:
	return heights.get(car, NAN)


## [param player] acts with [param car] in the calls that follow.
func act(player: PlayerRecord, car: String) -> void:
	native.call(&"set_driver", player.id, car, player.wallet.cash, player.wallet.bank)


func view() -> Array:
	var data: Variant = JSON.parse_string(native.call(&"view"))
	return data if data is Array else []


## The ticket of [param player]: of the car at hand, else of the other one.
func ticket(player: PlayerRecord, now: float) -> Dictionary:
	act(player, car_of(player, now))
	return parse(native.call(&"ticket", now))


## The vehicle [param player] means: the one they drive, on foot the one with a ticket.
func car_of(player: PlayerRecord, now: float) -> String:
	var lent := LENT + player.id
	if player.mode == PlayerModeSwitch.Mode.AUTO:
		return lent if player.borrowed_car else OWN + player.id
	act(player, lent)
	return lent if parse(native.call(&"ticket", now)).has("anlage") else OWN + player.id


func save() -> Dictionary:
	return parse(native.call(&"save"))


func restore(data: Variant) -> void:
	native.call(&"load", JSON.stringify(data if data is Dictionary else {}))
	stood.clear()


static func parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}


static func events(text: String) -> Array:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Array else []
