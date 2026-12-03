class_name PasswordHash
extends RefCounted
## Passwörter als PBKDF2-HMAC-SHA256 mit zufälligem Salz je Konto. Gespeichert wird nur
## {salz, runden, hash}; der Vergleich läuft in konstanter Zeit.

const SALT_BYTES := 16
const KEY_BYTES := 32
## Gemessen (G1d.1, Apple M, Godot-Release): 60 000 Runden 109 ms, also rund 180 ms.
const ROUNDS := 100000
## Weniger Runden nimmt der Server aus einer Datei nicht an.
const MIN_ROUNDS := 1000


## Neuer Eintrag {salz, runden, hash} für [param password].
static func create(password: String, rounds: int = ROUNDS) -> Dictionary:
	var salt := Crypto.new().generate_random_bytes(SALT_BYTES)
	return {
		"salz": Marshalls.raw_to_base64(salt),
		"runden": rounds,
		"hash": Marshalls.raw_to_base64(derive(password, salt, rounds)),
	}


## true, wenn [param password] zu [param entry] passt.
static func verify(password: String, entry: Dictionary) -> bool:
	if not is_entry(entry):
		return false
	var salt := Marshalls.base64_to_raw(str(entry["salz"]))
	var want := Marshalls.base64_to_raw(str(entry["hash"]))
	var got := derive(password, salt, int(entry["runden"]))
	return Crypto.new().constant_time_compare(got, want)


static func is_entry(entry: Variant) -> bool:
	if not entry is Dictionary:
		return false
	var d: Dictionary = entry
	var rounds: Variant = d.get("runden")
	return (
		d.get("salz") is String
		and d.get("hash") is String
		and (rounds is int or rounds is float)
		and int(rounds) >= MIN_ROUNDS
		and int(rounds) <= ROUNDS * 20
		and Marshalls.base64_to_raw(str(d["hash"])).size() == KEY_BYTES
	)


## PBKDF2-HMAC-SHA256, ein Block (32 Bytes).
static func derive(password: String, salt: PackedByteArray, rounds: int) -> PackedByteArray:
	var crypto := Crypto.new()
	var key := password.to_utf8_buffer()
	var block := salt.duplicate()
	block.append_array(PackedByteArray([0, 0, 0, 1]))
	var u := crypto.hmac_digest(HashingContext.HASH_SHA256, key, block)
	var acc: Array[int] = _words(u)
	for i: int in rounds - 1:
		u = crypto.hmac_digest(HashingContext.HASH_SHA256, key, u)
		for w: int in 4:
			acc[w] = acc[w] ^ u.decode_s64(w * 8)
	var out := PackedByteArray()
	out.resize(KEY_BYTES)
	for w: int in 4:
		out.encode_s64(w * 8, acc[w])
	return out


static func _words(data: PackedByteArray) -> Array[int]:
	return [data.decode_s64(0), data.decode_s64(8), data.decode_s64(16), data.decode_s64(24)]
