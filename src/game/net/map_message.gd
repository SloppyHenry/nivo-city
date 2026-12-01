class_name MapMessage
extends RefCounted
## Die Nachrichten zum Herunterladen einer Karte (`karte_holen`, `karte_stueck`).


## Bitte um das Stück [param index] der Karte des Servers.
static func request(request_id: int, player_id: String, index: int) -> Dictionary:
	return {
		"typ": GameMessage.KARTE_HOLEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"ab": index
	}


## Ein Stück der gepackten Karte in Base64 ([MapShare]).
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
