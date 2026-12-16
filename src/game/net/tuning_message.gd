class_name TuningMessage
extends RefCounted
## Message for buying a tuned build of the own car. The server answers with `geld_geaendert`
## and a `zustand`; every other player gets the new build with the next `profil`.

const AUTO_TUNEN := "auto_tunen"

const REQUESTS: Array[String] = [AUTO_TUNEN]

const FIELDS: Dictionary = {
	AUTO_TUNEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"bauplan": GameMessage.Kind.MAP,
	},
}


## Request to build [param plan] into the own car and pay the difference.
static func tune(request_id: int, player_id: String, plan: Dictionary) -> Dictionary:
	return {"typ": AUTO_TUNEN, "anfrage_id": request_id, "spieler_id": player_id, "bauplan": plan}
