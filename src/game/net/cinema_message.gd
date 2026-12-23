class_name CinemaMessage
extends RefCounted
## Messages of the cinemas (docs/concepts/KINO.md). PC and phone send `kino_aendern`; everybody
## in the hall gets the new `kino_stand` on every device. Only video ids and positions travel,
## never picture or sound.

const KINO_AENDERN := "kino_aendern"
const KINO_HOLEN := "kino_holen"
const KINO_STAND := "kino_stand"

const REQUESTS: Array[String] = [KINO_AENDERN, KINO_HOLEN]
## Only the game itself sends these actions, never the phone: they need the figure in the hall.
const GAME_ONLY: Array[String] = ["betreten", "verlassen", "gemeldet", "fehler"]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP

const FIELDS: Dictionary = {
	KINO_AENDERN: {"anfrage_id": W, "spieler_id": T, "aenderung": M},
	KINO_HOLEN: {"anfrage_id": W, "spieler_id": T},
	KINO_STAND: {"spieler_id": T, "kino": M},
}


## Request to change the hall the player sits in: [param wish] is {aktion, …} (`hall.rs`).
static func change(request_id: int, player_id: String, wish: Dictionary) -> Dictionary:
	return {
		"typ": KINO_AENDERN, "anfrage_id": request_id, "spieler_id": player_id, "aenderung": wish
	}


static func fetch(request_id: int, player_id: String) -> Dictionary:
	return {"typ": KINO_HOLEN, "anfrage_id": request_id, "spieler_id": player_id}


## The hall of [param player_id] ({} outside).
static func stand(player_id: String, hall: Dictionary) -> Dictionary:
	return {"typ": KINO_STAND, "spieler_id": player_id, "kino": hall}
