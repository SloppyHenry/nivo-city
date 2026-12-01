class_name PlayerName
extends RefCounted
## Prüft Spielernamen: 3–16 Zeichen aus Buchstaben (mit ä ö ü ß), Ziffern, Leerzeichen,
## `-` und `_`. Aus dem Namen entsteht die vorläufige Spieler-ID eines Gasts.

const MIN_LENGTH := 3
const MAX_LENGTH := 16
const ALLOWED := "abcdefghijklmnopqrstuvwxyzäöüß0123456789 -_"


## "" wenn [param name] (ohne Leerraum außen) brauchbar ist, sonst der Grund.
static func problem(name: String) -> String:
	var text := name.strip_edges()
	if text.length() < MIN_LENGTH or text.length() > MAX_LENGTH:
		return "Der Name braucht %d bis %d Zeichen." % [MIN_LENGTH, MAX_LENGTH]
	for ch: String in text:
		if not ALLOWED.contains(ch.to_lower()) and ch != "ẞ":
			return "Im Namen ist „%s“ nicht erlaubt." % ch
	if id_of(text) == GameMessage.LOCAL_PLAYER:
		return "Der Name „%s“ ist reserviert." % text
	return ""


static func is_valid(name: String) -> bool:
	return problem(name).is_empty()


## Vorläufige Spieler-ID zum Namen: Kleinschreibung ohne Leerraum außen.
static func id_of(name: String) -> String:
	return name.strip_edges().to_lower()
