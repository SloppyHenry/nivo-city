class_name TaxiDesk
extends RefCounted
## The server's taxi counter: names the price of a ride and books it. A ride starts on foot at
## the kerb (a stand or a hailed taxi); the route and the fare come from Rust ([MobilNet],
## [TaxiTariff]), the game only drives along the paid route.

const REASON := "taxi"
const OFF_TEXT := "Auf diesem Server fahren keine Taxis"
const FOOT_TEXT := "Ein Taxi nimmt dich nur zu Fuß mit"
const KERB_TEXT := "Stell dich an den Straßenrand"
const NO_ROAD_TEXT := "Dorthin führt keine Straße"
const NEAR_TEXT := "Das Ziel ist zu nah für ein Taxi"
const CASH_TEXT := "Dafür reicht dein Bargeld nicht (%d Gelt)"
## Shorter rides are refused, in m.
const MIN_METER := 40
const MAX_NAME := 40


## Answers `taxi_angebot` with the price and `taxi_fahrt` with the paid ride.
static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var trip := plan(core, player, Vector2(float(msg["x"]), float(msg["z"])))
	if trip.has("fehler"):
		return [GameMessage.error(LifeDesk.ERR_LIFE, str(trip["fehler"]), msg)]
	if str(msg["typ"]) == MobilMessage.TAXI_ANGEBOT:
		for key: String in ["punkte", "spuren", "rand"]:
			trip.erase(key)
		return [_reply(MobilMessage.TAXI_PREIS, msg, "angebot", trip)]
	var price := int(trip["preis"])
	if not player.wallet.book(-price, REASON, core.clock.seconds):
		return [GameMessage.error(LifeDesk.ERR_LIFE, CASH_TEXT % price, msg)]
	core.dirty = true
	player.taxi_m = MobilNet.taxi_allowance(int(trip["meter"]))
	var name := str(msg.get("name", "")).strip_edges().left(MAX_NAME)
	if not name.is_empty():
		trip["ziel"]["name"] = name
	return [
		_reply(MobilMessage.TAXI_LOS, msg, "fahrt", trip),
		GameMessage.money_changed(player.id, player.wallet.to_dict(), -price, REASON),
	]


## {punkte, spuren, rand, meter, preis, ziel: {x, z}} of a ride of [param player] to [param to], or
## {fehler} with the reason.
static func plan(core: ServerCore, player: PlayerRecord, to: Vector2) -> Dictionary:
	if core.mobil == null or not core.taxi.enabled:
		return {"fehler": OFF_TEXT}
	if player.mode != PlayerModeSwitch.Mode.FUSS or not player.has_spot:
		return {"fehler": FOOT_TEXT}
	if not core.mobil.taxi_kerb(player.position):
		return {"fehler": KERB_TEXT}
	var way := core.mobil.taxi_way(player.position, to)
	if way.is_empty():
		return {"fehler": NO_ROAD_TEXT}
	var meter := int(way.get("meter", 0))
	if meter < MIN_METER:
		return {"fehler": NEAR_TEXT}
	return {
		"punkte": way["punkte"],
		"spuren": way.get("spuren", []),
		"rand": float(way.get("rand", -1.0)),
		"meter": meter,
		"preis": core.taxi.fare(meter),
		"ziel": {"x": to.x, "z": to.y},
	}


static func _reply(type: String, msg: Dictionary, key: String, value: Dictionary) -> Dictionary:
	return {
		"typ": type,
		"anfrage_id": int(msg["anfrage_id"]),
		"spieler_id": str(msg["spieler_id"]),
		key: value,
	}
