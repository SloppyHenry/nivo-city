class_name PlayerToken
extends RefCounted
## Geheimes Token eines Spielernamens (Anmeldung ohne Passwort). Der Server vergibt es beim
## ersten Beitritt und speichert nur den SHA-256; der Client behält das Token.

const BYTES := 32


## Neues zufälliges Token als Hex-Text.
static func create() -> String:
	return Crypto.new().generate_random_bytes(BYTES).hex_encode()


## Was der Server vom Token aufhebt.
static func digest(token: String) -> String:
	return token.sha256_text()


static func is_digest(value: Variant) -> bool:
	if not value is String or (value as String).length() != 64:
		return false
	return (value as String).is_valid_hex_number()


static func matches(token: String, stored: String) -> bool:
	return not token.is_empty() and digest(token) == stored
