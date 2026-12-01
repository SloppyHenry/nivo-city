class_name ServerSections
extends RefCounted
## Die Abschnitte `profil`, `geld`, `uhr` und `lage`, die nur der Server schreibt:
## Standardwerte und Prüfung. Kaputte Angaben ergeben Standardwerte, nie einen Fehler.

const DEFAULT_NAME := "Gast"
const NAME_LENGTH := 16
## Fester Startwert, aus dem die Figur ohne eigenes Profil entsteht.
const DEFAULT_AVATAR_SEED := 4242
## Größter Avatar-Eintrag als JSON-Text.
const MAX_AVATAR_LENGTH := 4096
## Höchster Wert von `modus` ([enum PlayerModeSwitch.Mode]). Bewusst ohne Verweis auf die
## Klasse: [SaveGame] soll sich ohne Spielwelt und Autoloads übersetzen lassen.
const MAX_MODE := 2


## Alle drei Abschnitte eines neuen Spielers.
static func defaults(play_seconds: float = 0.0) -> Dictionary:
	return {
		"profil": {"name": DEFAULT_NAME, "avatar": {"seed": DEFAULT_AVATAR_SEED}},
		"geld": {"bar": Wallet.START_CASH, "konto": 0},
		"uhr": {"sekunden": play_seconds},
	}


## Bereinigte Abschnitte aus [param raw] (Dictionary mit `profil`, `geld`, `uhr`).
static func sanitize(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	return {
		"profil": profile(d.get("profil")),
		"geld": money(d.get("geld")),
		"uhr": clock(d.get("uhr")),
	}


static func profile(raw: Variant) -> Dictionary:
	var out: Dictionary = defaults()["profil"]
	if not raw is Dictionary:
		return out
	var d: Dictionary = raw
	var name: Variant = d.get("name")
	if name is String and not (name as String).strip_edges().is_empty():
		out["name"] = (name as String).strip_edges().left(NAME_LENGTH)
	var avatar: Variant = d.get("avatar")
	if avatar is Dictionary and not (avatar as Dictionary).is_empty():
		if JSON.stringify(avatar).length() <= MAX_AVATAR_LENGTH:
			out["avatar"] = _canonical(avatar)
	return out


static func money(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	return {
		"bar": _amount(d.get("bar"), Wallet.START_CASH),
		"konto": _amount(d.get("konto"), 0),
	}


static func clock(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	var value: Variant = d.get("sekunden")
	var seconds := float(value) if _is_number(value) else 0.0
	return {"sekunden": clampf(seconds, 0.0, GameClock.MAX_SECONDS)}


## Geprüfte `lage` {x, z, yaw, modus}; {} wenn etwas fehlt oder nicht passt.
static func spot(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	for key: String in ["x", "z", "yaw", "modus"]:
		if not _is_number(d.get(key)):
			return {}
	var x := float(d["x"])
	var z := float(d["z"])
	var mode := int(d["modus"])
	if absf(x) >= SaveGame.LIMIT or absf(z) >= SaveGame.LIMIT or mode < 0 or mode > MAX_MODE:
		return {}
	return {"x": x, "z": z, "yaw": float(d["yaw"]), "modus": mode}


## Tiefe Kopie, in der ganze Zahlen wieder `int` sind (JSON liest alle als `float`).
static func _canonical(value: Variant) -> Variant:
	if value is float and is_finite(value) and floorf(value) == value:
		return int(value)
	if value is Array:
		return (value as Array).map(_canonical)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _canonical(value[key])
		return out
	return value


static func _amount(value: Variant, fallback: int) -> int:
	if not _is_number(value):
		return fallback
	return int(clampf(float(value), 0.0, float(Wallet.MAX_AMOUNT)))


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
