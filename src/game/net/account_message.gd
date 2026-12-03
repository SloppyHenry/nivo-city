class_name AccountMessage
extends RefCounted
## Konten-Nachrichten (G1d): vor dem `hallo` registrieren, anmelden, abmelden.
## Anfragen tragen `spieler_id` [constant GUEST]; `bleiben` ist 0 oder 1.

const REGISTRIEREN := "registrieren"
const ANMELDEN := "anmelden"
const ABMELDEN := "abmelden"
const ANGEMELDET := "angemeldet"
const ABGEMELDET := "abgemeldet"
## Spieler-ID einer Verbindung, die noch kein Konto gewählt hat.
const GUEST := "gast"
## Fehlercode zu Konten; `feld` sagt, welches Eingabefeld gemeint ist.
const ERR_ACCOUNT := "konto"
const NO_ACCOUNTS := "Dieser Server führt keine Konten."

const W := GameMessage.Kind.WHOLE
const T := GameMessage.Kind.TEXT

const FIELDS: Dictionary = {
	REGISTRIEREN:
	{"anfrage_id": W, "spieler_id": T, "nick": T, "email": T, "passwort": T, "bleiben": W},
	ANMELDEN: {"anfrage_id": W, "spieler_id": T, "kennung": T, "passwort": T, "bleiben": W},
	ABMELDEN: {"anfrage_id": W, "spieler_id": T, "sitzung": T},
	ANGEMELDET:
	{"anfrage_id": W, "spieler_id": T, "konto": T, "nick": T, "sitzung": T, "ablauf": W},
	ABGEMELDET: {"anfrage_id": W, "spieler_id": T},
}
## Alter G1c-Schlüssel des gleichnamigen Spielers (Übernahme in das neue Konto).
const OPTIONAL: Dictionary = {REGISTRIEREN: {"alter_schluessel": T}}


static func is_request(type: String) -> bool:
	return type in [REGISTRIEREN, ANMELDEN, ABMELDEN]


static func register(
	request_id: int, nick: String, email: String, password: String, stay: bool, old_key := ""
) -> Dictionary:
	var out := {
		"typ": REGISTRIEREN,
		"anfrage_id": request_id,
		"spieler_id": GUEST,
		"nick": nick,
		"email": email,
		"passwort": password,
		"bleiben": int(stay),
	}
	if not old_key.is_empty():
		out["alter_schluessel"] = old_key
	return out


static func login(request_id: int, login_name: String, password: String, stay: bool) -> Dictionary:
	return {
		"typ": ANMELDEN,
		"anfrage_id": request_id,
		"spieler_id": GUEST,
		"kennung": login_name,
		"passwort": password,
		"bleiben": int(stay),
	}


static func logout(request_id: int, session: String) -> Dictionary:
	return {"typ": ABMELDEN, "anfrage_id": request_id, "spieler_id": GUEST, "sitzung": session}


## Antwort auf [param request] aus dem Ergebnis von [AccountService].
static func reply(request: Dictionary, result: Dictionary) -> Dictionary:
	if result.has("feld"):
		var out := GameMessage.error(ERR_ACCOUNT, str(result["text"]), request)
		out["feld"] = str(result["feld"])
		return out
	if not result.has("konto"):
		return {"typ": ABGEMELDET, "anfrage_id": int(request["anfrage_id"]), "spieler_id": GUEST}
	var out := {"typ": ANGEMELDET, "anfrage_id": int(request["anfrage_id"]), "spieler_id": GUEST}
	for key: String in ["konto", "nick", "sitzung", "ablauf"]:
		out[key] = result[key]
	return out
