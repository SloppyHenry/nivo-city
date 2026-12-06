class_name PlayerName
extends RefCounted
## Validates player names: 3–16 characters of letters (including ä ö ü ß), digits, spaces,
## `-` and `_`. The name gives a guest's provisional player ID.

const MIN_LENGTH := 3
const MAX_LENGTH := 16
const ALLOWED := "abcdefghijklmnopqrstuvwxyzäöüß0123456789 -_"


## "" if [param name] (trimmed) is usable, otherwise the reason.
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


## Provisional player ID for the name: lowercase, trimmed.
static func id_of(name: String) -> String:
	return name.strip_edges().to_lower()
