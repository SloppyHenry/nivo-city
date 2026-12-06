class_name MapMessage
extends RefCounted
## The messages for downloading a map (`karte_holen`, `karte_stueck`).


## Request for chunk [param index] of the server's map.
static func request(request_id: int, player_id: String, index: int) -> Dictionary:
	return {
		"typ": GameMessage.KARTE_HOLEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"ab": index
	}


## One chunk of the packed map in Base64 ([MapShare]).
static func part(
	request: Dictionary, parts: int, size: int, checksum: String, data: String
) -> Dictionary:
	return {
		"typ": GameMessage.KARTE_STUECK,
		"anfrage_id": int(request["anfrage_id"]),
		"spieler_id": str(request["spieler_id"]),
		"ab": int(request["ab"]),
		"teile": parts,
		"groesse": size,
		"pruefsumme": checksum,
		"daten": data,
	}
