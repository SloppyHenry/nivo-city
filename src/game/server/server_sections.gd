class_name ServerSections
extends RefCounted
## The sections `profil`, `geld`, `uhr`, `lage`, `leben` and `handy` that only the server writes:
## defaults and validation. Broken values give defaults, never an error.

const DEFAULT_NAME := "Gast"
const NAME_LENGTH := 16
## Fixed seed from which the figure without an own profile is created.
const DEFAULT_AVATAR_SEED := 4242
## Highest value of `modus` ([enum PlayerModeSwitch.Mode]). Deliberately without a reference to the
## class: [SaveGame] should compile without the game world and autoloads.
const MAX_MODE := 4  # BOOT
## A taxi ride is not resumed: whoever left in a taxi comes back on foot.
const TAXI_MODE := 3
const FOOT_MODE := 1


## All three sections of a new player.
static func defaults(play_seconds: float = 0.0) -> Dictionary:
	return {
		"profil": {"name": DEFAULT_NAME, "avatar": {"seed": DEFAULT_AVATAR_SEED}},
		"geld": {"bar": Wallet.START_CASH, "konto": 0},
		"uhr": {"sekunden": play_seconds, "wetter": WeatherSettings.preset()},
	}


## Sanitized sections from [param raw] (dictionary with `profil`, `geld`, `uhr`);
## `leben` and `handy` only if [param raw] has them.
static func sanitize(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	var out := {
		"profil": profile(d.get("profil")),
		"geld": money(d.get("geld")),
		"uhr": clock(d.get("uhr")),
	}
	if d.get("leben") is Dictionary:
		out["leben"] = LifeRules.sanitize(d["leben"])
	if d.get("handy") is Dictionary:
		out["handy"] = LifeRules.sanitize_phone(d["handy"])
	if d.get("musik") is Dictionary:
		out["musik"] = MusicRules.sanitize(d["musik"])
	if d.get("post") is Dictionary:
		out["post"] = PhoneRules.sanitize_mail(d["post"])
	if d.get("hinweis") is String:
		out["hinweis"] = (d["hinweis"] as String).left(HomeMove.MAX_NOTICE)
	if d.get("tiere") is Dictionary:
		out["tiere"] = PetRules.sanitize(d["tiere"])
	if d.get("beziehungen") is Dictionary:
		out["beziehungen"] = RelationRules.sanitize(d["beziehungen"])
	return out


static func profile(raw: Variant) -> Dictionary:
	var out: Dictionary = defaults()["profil"]
	if not raw is Dictionary:
		return out
	var d: Dictionary = raw
	var name: Variant = d.get("name")
	if name is String and not (name as String).strip_edges().is_empty():
		out["name"] = (name as String).strip_edges().left(NAME_LENGTH)
	var avatar := AvatarCheck.clean(d.get("avatar"))
	if not avatar.is_empty():
		out["avatar"] = avatar
	if d.get("auto") is Dictionary and not (d["auto"] as Dictionary).is_empty():
		out["auto"] = TuningRules.sanitize(d["auto"])
	var garage := TuningRules.sanitize_garage(d.get("auto"), d.get("garage"))
	if not garage.is_empty():
		out["garage"] = garage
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
	var out := {
		"sekunden": clampf(seconds, 0.0, GameClock.MAX_SECONDS),
		"wetter": WeatherSettings.sanitize(d.get("wetter")),
	}
	var rule := MapEnvironment.sanitize_rule(d.get("tag"))
	if not rule.is_empty():
		out["tag"] = rule
	return out


## Validated `lage` {x, z, yaw, modus}; {} if something is missing or doesn't fit.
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
	if mode == TAXI_MODE or mode == 0:  # 0: the former bird view of old saves
		mode = FOOT_MODE
	var out := {"x": x, "z": z, "yaw": float(d["yaw"]), "modus": mode}
	var place := ServerPlace.of(d.get("ort"))
	if not place.is_empty():
		out["ort"] = place
	return out


static func _amount(value: Variant, fallback: int) -> int:
	if not _is_number(value):
		return fallback
	return int(clampf(float(value), 0.0, float(Wallet.MAX_AMOUNT)))


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
