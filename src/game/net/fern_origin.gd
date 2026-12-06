class_name FernOrigin
extends RefCounted
## Origin of the guests that the admin service passes through via remote access (iroh).
## It connects to the game server itself for every guest and appends `fern_ip`,
## `fern_zeit` and `fern_mac` (HMAC-SHA256 with the service secret) to the WebSocket address.
## Without a valid, fresh signature the TCP peer still counts.

## How far `fern_zeit` may differ from the own clock (seconds).
const MAX_SKEW := 120
const MAX_LENGTH := 80
const PREFIX := "nivo-fern"

## Dienst-Geheimnis (`NPC_DIENST_GEHEIMNIS`); leer = nichts glauben.
static var secret: String = ""


## Signature as in the admin service (`fern/annahme.rs`).
static func mac(key: String, ip: String, time: int) -> String:
	var text := "%s:%s:%d" % [PREFIX, ip, time]
	var digest := Crypto.new().hmac_digest(
		HashingContext.HASH_SHA256, key.to_utf8_buffer(), text.to_utf8_buffer()
	)
	return digest.hex_encode()


## Passed-through address from the requested [param url] or "" (missing, wrong, too old).
static func read(url: String, key: String, now: int) -> String:
	var at := url.find("?")
	if key.is_empty() or at < 0:
		return ""
	var params := {}
	for pair: String in url.substr(at + 1).split("&", false):
		params[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	var ip := str(params.get("fern_ip", ""))
	var time := str(params.get("fern_zeit", ""))
	if ip.is_empty() or ip.length() > MAX_LENGTH or not time.is_valid_int():
		return ""
	if absi(now - time.to_int()) > MAX_SKEW or not _plain(ip):
		return ""
	return ip if _same(str(params.get("fern_mac", "")), mac(key, ip, time.to_int())) else ""


## Only digits, letters, dot and colon (IPv4, IPv6, `iroh:<id>`).
static func _plain(text: String) -> bool:
	for c: String in text:
		if not (c.is_valid_hex_number() or c in ".:" or (c >= "a" and c <= "z")):
			return false
	return true


## Constant-time comparison.
static func _same(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff := 0
	for i: int in a.length():
		diff |= a.unicode_at(i) ^ b.unicode_at(i)
	return diff == 0
