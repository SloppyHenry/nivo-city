class_name MetroMessage
extends RefCounted
## Messages of what passengers use in the trains ([MetroDesk]): seats and tilting windows.

## Uses the thing `nummer` of the kind `art` ([constant UP], [constant SEAT], [constant SASH]) in
## the car the player is in.
const UBAHN_NUTZEN := "ubahn_nutzen"
## Asks for the state of all trains.
const UBAHN_HOLEN := "ubahn_holen"
## `zuege`: [{linie, zug, fenster: [car, mask, …], sitze: [[car, seat, player], …]}]; `alle` = 1:
## trains that are not in it have nothing open and nobody sitting.
const UBAHN_STAND := "ubahn_stand"

const UP := 0
const SEAT := 1
const SASH := 2

const REQUESTS: Array[String] = [UBAHN_NUTZEN, UBAHN_HOLEN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	UBAHN_NUTZEN: {"anfrage_id": W, "spieler_id": T, "art": W, "nummer": W},
	UBAHN_HOLEN: {"anfrage_id": W, "spieler_id": T},
	UBAHN_STAND: {"spieler_id": T, "zuege": GameMessage.Kind.LIST, "alle": W},
}


static func use(request_id: int, player_id: String, kind: int, number: int) -> Dictionary:
	return {
		"typ": UBAHN_NUTZEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"art": kind,
		"nummer": number,
	}


static func ask(request_id: int, player_id: String) -> Dictionary:
	return {"typ": UBAHN_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


static func state(player_id: String, trains: Array, all: bool) -> Dictionary:
	return {"typ": UBAHN_STAND, "spieler_id": player_id, "zuege": trains, "alle": int(all)}
