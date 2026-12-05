class_name FernAddress
extends RefCounted
## Adressen für Server ohne Portfreigabe (docs/server/RELAY.md): Einladungscode
## `NIVO-7K3Q-M9XA`, Link `nivo://join/…` oder volle Server-ID (52 Zeichen Base32, oder
## 64 Hex). Erkennt die Form auch ohne Rust-Bibliothek, damit der Fehler verständlich ist.

const NATIVE := &"IrohLink"
const LINK_PREFIX := "nivo://join/"
## Zeichen der Codes: ohne 0/O/1/I/L (wie beim Koordinator).
const CODE_CHARS := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
const BASE32_CHARS := "abcdefghijklmnopqrstuvwxyz234567"
const ID_LENGTH := 52
const NO_LIBRARY := "Server-Codes brauchen die Netz-Bibliothek des Spiels (native/bin fehlt)"
## Koordinator (wie `native/rust/src/fern/mod.rs`); `NIVO_KOORDINATOR` setzt einen anderen.
const COORDINATOR := "https://nivo-game.de"

static var _available := ClassDB.class_exists(NATIVE)


static func available() -> bool:
	return _available


static func coordinator() -> String:
	var own := OS.get_environment("NIVO_KOORDINATOR").strip_edges().trim_suffix("/")
	return own if not own.is_empty() else COORDINATOR


## true für Code, Link oder volle ID.
static func is_fern(text: String) -> bool:
	return not normalize(text).is_empty()


## `NIVO-XXXX-XXXX`, volle ID (klein) oder "" für alles andere (z. B. `rechner:port`).
static func normalize(text: String) -> String:
	var rest := text.strip_edges()
	if rest.to_lower().begins_with(LINK_PREFIX):
		rest = rest.substr(LINK_PREFIX.length())
	rest = rest.get_slice("#", 0).trim_suffix("/")
	if _is_id(rest.to_lower()):
		return rest.to_lower()
	var code := rest.to_upper().replace("-", "").replace(" ", "")
	if code.begins_with("NIVO"):
		code = code.substr(4)
	if code.length() != 8:
		return ""
	for c: String in code:
		if not CODE_CHARS.contains(c):
			return ""
	return "NIVO-%s-%s" % [code.left(4), code.right(4)]


static func is_code(text: String) -> bool:
	return normalize(text).begins_with("NIVO-")


## Einladungslink zu Code oder ID.
static func link(normalized: String) -> String:
	return LINK_PREFIX + normalized


static func _is_id(text: String) -> bool:
	if text.length() == 64:
		return text.is_valid_hex_number()
	if text.length() != ID_LENGTH:
		return false
	for c: String in text:
		if not BASE32_CHARS.contains(c):
			return false
	return true
