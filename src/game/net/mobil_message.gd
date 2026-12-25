class_name MobilMessage
extends RefCounted
## Messages of the electric car, charging and navigation (docs/concepts/PHASE4_MOBIL.md).
## [LifeMessage.FIELDS] knows their fields.

const LADEN_STARTEN := "laden_starten"
const LADEN_BEENDEN := "laden_beenden"
const STADTPLAN_HOLEN := "stadtplan_holen"
const STADTPLAN := "stadtplan"
## Buildings of the 3D map in parts ([member MobilNet.buildings]).
const GEBAEUDE_HOLEN := "gebaeude_holen"
const GEBAEUDE := "gebaeude"
const ORT_HOLEN := "ort_holen"
const ORT := "ort"
## Sets the goal ({x, z, name?}) or clears it (`loeschen` 1).
const NAVI_ZIEL := "navi_ziel"
const NAVI_ROUTE := "navi_route"
## Taxi: the price to a goal ({x, z}) and the paid ride ({x, z, name?}).
const TAXI_ANGEBOT := "taxi_angebot"
const TAXI_PREIS := "taxi_preis"
const TAXI_FAHRT := "taxi_fahrt"
const TAXI_LOS := "taxi_los"
## Own car ([OwnCarDesk]): getting in (`eigen` 1 = the own car, 0 = another), leaving it at
## {x, z, yaw}, and the tow service to a kerb spot near home.
const AUTO_EINSTEIGEN := "auto_einsteigen"
const AUTO_ABSTELLEN := "auto_abstellen"
const AUTO_HOLEN := "auto_holen"
## Locate the own car (phone): answered with `auto_ort` {ort: {x, z, yaw, geparkt, modell}}, to
## the app and the game, where the car blinks and honks.
const AUTO_ORTEN := "auto_orten"
const AUTO_ORT := "auto_ort"

const REQUESTS := [
	LADEN_STARTEN,
	LADEN_BEENDEN,
	STADTPLAN_HOLEN,
	GEBAEUDE_HOLEN,
	ORT_HOLEN,
	NAVI_ZIEL,
	TAXI_ANGEBOT,
	TAXI_FAHRT,
	AUTO_EINSTEIGEN,
	AUTO_ABSTELLEN,
	AUTO_HOLEN,
	AUTO_ORTEN,
	BoatMessage.FETCH,
	BoatMessage.BOARD,
]
## Answers only for the connection that asked.
const PRIVATE := [STADTPLAN, GEBAEUDE, ORT, TAXI_PREIS, TAXI_LOS]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP
const N := GameMessage.Kind.NUMBER

const FIELDS: Dictionary = {
	LADEN_STARTEN: {"anfrage_id": W, "spieler_id": T, "saeule": T},
	LADEN_BEENDEN: {"anfrage_id": W, "spieler_id": T},
	STADTPLAN_HOLEN: {"anfrage_id": W, "spieler_id": T},
	STADTPLAN: {"anfrage_id": W, "spieler_id": T, "plan": M},
	GEBAEUDE_HOLEN: {"anfrage_id": W, "spieler_id": T, "teil": W},
	GEBAEUDE: {"anfrage_id": W, "spieler_id": T, "teil": M},
	ORT_HOLEN: {"anfrage_id": W, "spieler_id": T},
	ORT: {"anfrage_id": W, "spieler_id": T, "ort": M},
	NAVI_ZIEL: {"anfrage_id": W, "spieler_id": T},
	NAVI_ROUTE: {"spieler_id": T, "navi": M},
	TAXI_ANGEBOT: {"anfrage_id": W, "spieler_id": T, "x": N, "z": N},
	TAXI_PREIS: {"anfrage_id": W, "spieler_id": T, "angebot": M},
	TAXI_FAHRT: {"anfrage_id": W, "spieler_id": T, "x": N, "z": N},
	TAXI_LOS: {"anfrage_id": W, "spieler_id": T, "fahrt": M},
	AUTO_EINSTEIGEN: {"anfrage_id": W, "spieler_id": T, "eigen": W},
	AUTO_ABSTELLEN: {"anfrage_id": W, "spieler_id": T, "x": N, "z": N, "yaw": N},
	AUTO_HOLEN: {"anfrage_id": W, "spieler_id": T},
	AUTO_ORTEN: {"anfrage_id": W, "spieler_id": T},
	AUTO_ORT: {"anfrage_id": W, "spieler_id": T, "ort": M},
	BoatMessage.FETCH: {"anfrage_id": W, "spieler_id": T},
	BoatMessage.BOARD: {"anfrage_id": W, "spieler_id": T, "nr": W},
	BoatMessage.LIST: {"spieler_id": T, "liste": GameMessage.Kind.LIST},
}
const OPTIONAL: Dictionary = {
	NAVI_ZIEL: {"x": N, "z": N, "name": T, "loeschen": W},
	NAVI_ROUTE: {"anfrage_id": W},
	TAXI_FAHRT: {"name": T},
	# Where the own car stands ([OwnCarDesk]) and what its stereo plays outside ([CarStereo]).
	GameMessage.PROFIL: {"geparkt": M, "auto_musik": M},
	# The car taken over from the traffic ([TakenCar]); `wieder` 1 = the one left standing before.
	# `nummer`: its number in the server's traffic, which it leaves ([TakenTraffic]).
	AUTO_EINSTEIGEN: {"wagen": M, "wieder": W, TakenCar.NUMBER: W},
}


static func start_charge(request_id: int, player_id: String, station: String) -> Dictionary:
	return {
		"typ": LADEN_STARTEN, "anfrage_id": request_id, "spieler_id": player_id, "saeule": station
	}


static func buildings(request_id: int, player_id: String, part: int) -> Dictionary:
	return {"typ": GEBAEUDE_HOLEN, "anfrage_id": request_id, "spieler_id": player_id, "teil": part}


static func simple(type: String, request_id: int, player_id: String) -> Dictionary:
	return {"typ": type, "anfrage_id": request_id, "spieler_id": player_id}


## Goal at ([param x], [param z]) named [param name].
static func goal(request_id: int, player_id: String, x: float, z: float, name := "") -> Dictionary:
	var out := {"typ": NAVI_ZIEL, "anfrage_id": request_id, "spieler_id": player_id, "x": x, "z": z}
	if not name.is_empty():
		out["name"] = name
	return out


static func clear_goal(request_id: int, player_id: String) -> Dictionary:
	return {"typ": NAVI_ZIEL, "anfrage_id": request_id, "spieler_id": player_id, "loeschen": 1}


## [param navi] {ziel: {x, z, name}, punkte, meter} or {} without a goal; `angekommen` 1 once
## the goal is reached.
static func route(player_id: String, navi: Dictionary) -> Dictionary:
	return {"typ": NAVI_ROUTE, "spieler_id": player_id, "navi": navi}


## Asks what a taxi ride to ([param x], [param z]) costs.
static func taxi_offer(request_id: int, player_id: String, x: float, z: float) -> Dictionary:
	return {"typ": TAXI_ANGEBOT, "anfrage_id": request_id, "spieler_id": player_id, "x": x, "z": z}


## Pays the ride to ([param x], [param z]) named [param name] and starts it.
static func taxi_ride(
	request_id: int, player_id: String, x: float, z: float, name := ""
) -> Dictionary:
	var out := {
		"typ": TAXI_FAHRT, "anfrage_id": request_id, "spieler_id": player_id, "x": x, "z": z
	}
	if not name.is_empty():
		out["name"] = name
	return out


## Gets into a car: [param own] the own one (the server checks the distance) or another one,
## [param taken] ([TakenCar], {} = not said); [param again] = the one left standing before;
## [param number] = straight out of the server's traffic (-1 = not).
static func board(
	request_id: int, player_id: String, own: bool, taken := {}, again := false, number := -1
) -> Dictionary:
	var out := {
		"typ": AUTO_EINSTEIGEN, "anfrage_id": request_id, "spieler_id": player_id, "eigen": int(own)
	}
	if not taken.is_empty():
		out["wagen"] = taken
		out["wieder"] = int(again)
	if number >= 0:
		out[TakenCar.NUMBER] = number
	return out


## Left the own car at [param at] facing [param yaw].
static func leave_car(request_id: int, player_id: String, at: Vector2, yaw: float) -> Dictionary:
	return {
		"typ": AUTO_ABSTELLEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"x": at.x,
		"z": at.y,
		"yaw": yaw,
	}
