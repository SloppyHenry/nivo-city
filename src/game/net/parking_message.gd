class_name ParkingMessage
extends RefCounted
## Messages of the parking sites ([ParkingDesk], docs/concepts/PARKING.md): the buttons at the
## entrance, the machine and the way out, and the state for everyone.

## Button at the entrance of `anlage`; the size of the vehicle in m (optional: a car).
const PARKEN_EINFAHRT := "parken_einfahrt"
## Pays the ticket inside, on foot or in the car.
const PARKEN_ZAHLEN := "parken_zahlen"
## Button at the way out.
const PARKEN_AUSFAHRT := "parken_ausfahrt"
## Asks for the state.
const PARKEN_HOLEN := "parken_holen"
## `anlagen`: [{id, frei, gesamt, ebenen: {level: free}, schranken: [1 = up]}], `schein`:
## {anlage, seit, betrag, frei_bis, offen}, only `offen` without a ticket.
const PARKEN_STAND := "parken_stand"
## A car left in a lane was moved to {x, z, yaw} in bay `platz`; `auto` is "eigen" or "geliehen".
const PARKEN_UMGESETZT := "parken_umgesetzt"

const REQUESTS: Array[String] = [PARKEN_EINFAHRT, PARKEN_ZAHLEN, PARKEN_AUSFAHRT, PARKEN_HOLEN]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const N := GameMessage.Kind.NUMBER

const FIELDS: Dictionary = {
	PARKEN_EINFAHRT: {"anfrage_id": W, "spieler_id": T, "anlage": T},
	PARKEN_ZAHLEN: {"anfrage_id": W, "spieler_id": T, "anlage": T},
	PARKEN_AUSFAHRT: {"anfrage_id": W, "spieler_id": T, "anlage": T},
	PARKEN_HOLEN: {"anfrage_id": W, "spieler_id": T},
	PARKEN_STAND:
	{"spieler_id": T, "anlagen": GameMessage.Kind.LIST, "schein": GameMessage.Kind.MAP},
	PARKEN_UMGESETZT: {"spieler_id": T, "auto": T, "platz": T, "x": N, "z": N, "yaw": N},
}
const OPTIONAL: Dictionary = {
	PARKEN_EINFAHRT: {"laenge": N, "breite": N, "hoehe": N},
	PARKEN_STAND: {"anfrage_id": W},
}


## One of the buttons at [param site].
static func button(type: String, request_id: int, player_id: String, site: String) -> Dictionary:
	return {"typ": type, "anfrage_id": request_id, "spieler_id": player_id, "anlage": site}


## The button at the entrance for a vehicle of [param size] (length, width, height).
static func enter(request_id: int, player_id: String, site: String, size: Vector3) -> Dictionary:
	var out := button(PARKEN_EINFAHRT, request_id, player_id, site)
	out.merge({"laenge": size.x, "breite": size.y, "hoehe": size.z})
	return out


static func ask(request_id: int, player_id: String) -> Dictionary:
	return {"typ": PARKEN_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


static func state(player_id: String, sites: Array, ticket: Dictionary) -> Dictionary:
	return {"typ": PARKEN_STAND, "spieler_id": player_id, "anlagen": sites, "schein": ticket}


static func moved(player_id: String, car: String, event: Dictionary) -> Dictionary:
	return {
		"typ": PARKEN_UMGESETZT,
		"spieler_id": player_id,
		"auto": car,
		"platz": str(event["platz"]),
		"x": float(event["x"]),
		"z": float(event["z"]),
		"yaw": float(event["yaw"]),
	}
