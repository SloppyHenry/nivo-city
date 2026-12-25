class_name MusicMessage
extends RefCounted
## Messages of the music player and the radio (docs/concepts/MUSIK.md). PC and phone send
## `musik_aendern`; every device of the account gets the new `musik_stand`. The catalog goes
## only to the app that asked.

const MUSIK_AENDERN := "musik_aendern"
const MUSIK_STAND := "musik_stand"
const MUSIK_KATALOG_HOLEN := "musik_katalog_holen"
const MUSIK_KATALOG := "musik_katalog"
## For players indoors: loud cars out in the street close by, [{id, x, z}] ([StereoBroadcast]).
## What they play comes with their `profil`.
const AUTO_MUSIK_NAH := "auto_musik_nah"

const REQUESTS: Array[String] = [MUSIK_AENDERN, MUSIK_KATALOG_HOLEN]
## Answers only for the connection that asked.
const PRIVATE: Array[String] = [MUSIK_KATALOG]

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT
const M := GameMessage.Kind.MAP

const FIELDS: Dictionary = {
	MUSIK_AENDERN: {"anfrage_id": W, "spieler_id": T, "aenderung": M},
	AUTO_MUSIK_NAH: {"spieler_id": T, "liste": GameMessage.Kind.LIST},
	MUSIK_STAND: {"spieler_id": T, "musik": M},
	MUSIK_KATALOG_HOLEN: {"anfrage_id": W, "spieler_id": T},
	MUSIK_KATALOG: {"anfrage_id": W, "spieler_id": T, "katalog": M},
}


## Request to change the music player: [param change] is {aktion, …} (see `musik.rs`).
static func change(request_id: int, player_id: String, change_wish: Dictionary) -> Dictionary:
	return {
		"typ": MUSIK_AENDERN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"aenderung": change_wish,
	}


## The music player of [param player_id] as [method MusicRules.view] shows it.
static func stand(player_id: String, view: Dictionary) -> Dictionary:
	return {"typ": MUSIK_STAND, "spieler_id": player_id, "musik": view}
