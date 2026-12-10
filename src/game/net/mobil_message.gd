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

const REQUESTS := [
	LADEN_STARTEN, LADEN_BEENDEN, STADTPLAN_HOLEN, GEBAEUDE_HOLEN, ORT_HOLEN, NAVI_ZIEL
]
## Answers only for the connection that asked.
const PRIVATE := [STADTPLAN, GEBAEUDE, ORT]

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
}
const OPTIONAL: Dictionary = {
	NAVI_ZIEL: {"x": N, "z": N, "name": T, "loeschen": W},
	NAVI_ROUTE: {"anfrage_id": W},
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
