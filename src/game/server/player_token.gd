class_name PlayerToken
extends RefCounted
## Secret token of a player name (login without a password). The server issues it on the
## first join and stores only its SHA-256; the client keeps the token.

const BYTES := 32


## New random token as hex text.
static func create() -> String:
	return Crypto.new().generate_random_bytes(BYTES).hex_encode()


## What the server keeps of the token.
static func digest(token: String) -> String:
	return token.sha256_text()


static func is_digest(value: Variant) -> bool:
	if not value is String or (value as String).length() != 64:
		return false
	return (value as String).is_valid_hex_number()


static func matches(token: String, stored: String) -> bool:
	return not token.is_empty() and digest(token) == stored
