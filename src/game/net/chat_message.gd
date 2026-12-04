class_name ChatMessage
extends RefCounted
## Chat (G1e) und Zusatzfelder der Server-Verwaltung: Der Gast schickt `chat_senden`, der
## Server verteilt `chat` an alle; `chat_weg` nimmt eine Zeile zurück (Verwaltung).
## Dazu kommen das Beitrittspasswort im `hallo` und Angaben zum Server in der Auskunft.

const CHAT_SENDEN := "chat_senden"
const CHAT := "chat"
const CHAT_WEG := "chat_weg"
## Längste Chatzeile in Zeichen.
const MAX_TEXT := 200
## Absender-ID für Meldungen des Servers.
const SERVER := ""

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	CHAT_SENDEN: {"anfrage_id": W, "spieler_id": T, "text": T},
	CHAT: {"spieler_id": T, "id": W, "von": T, "name": T, "text": T},
	CHAT_WEG: {"spieler_id": T, "id": W},
}
const OPTIONAL: Dictionary = {
	GameMessage.HALLO: {"server_passwort": T},
	GameMessage.AUSKUNFT_ANTWORT:
	{
		"server_name": T,
		"konten_url": T,
		"koordinator": T,
		"konten_ziel": T,
		"passwort": W,
		"max": W,
		"begruessung": T,
	},
}


static func send(request_id: int, player_id: String, text: String) -> Dictionary:
	return {"typ": CHAT_SENDEN, "anfrage_id": request_id, "spieler_id": player_id, "text": text}


## Zeile [param id] an [param to]; [param from] ist leer bei Meldungen des Servers.
static func line(to: String, id: int, from: String, name: String, text: String) -> Dictionary:
	return {"typ": CHAT, "spieler_id": to, "id": id, "von": from, "name": name, "text": text}


static func removed(to: String, id: int) -> Dictionary:
	return {"typ": CHAT_WEG, "spieler_id": to, "id": id}


## Chattext ohne Steuerzeichen, außen ohne Leerraum, höchstens [constant MAX_TEXT] Zeichen.
static func clean(text: String) -> String:
	var out := ""
	for ch: String in text:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.strip_edges().left(MAX_TEXT)
