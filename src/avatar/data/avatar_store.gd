class_name AvatarStore
extends RefCounted
## Das zuletzt im Editor bestätigte Profil (`user://avatar.json`): Vorschlag für den
## Editor und Figur im Mehrspieler. Spielstände führen ihr eigenes Profil (Server).

const PATH := "user://avatar.json"
const MAX_BYTES := 16 * 1024

## Dateipfad; Tests setzen einen eigenen.
static var path: String = PATH


static func save(player_name: String, avatar: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	return f.store_string(JSON.stringify({"name": player_name, "avatar": avatar}, "\t"))


## Gespeicherter Name; "" ohne brauchbaren Eintrag.
static func player_name() -> String:
	var name: Variant = _read().get("name")
	return name if name is String and PlayerName.is_valid(name) else ""


## Gespeichertes Profil (geprüft); {} ohne brauchbaren Eintrag.
static func avatar() -> Dictionary:
	return AvatarCheck.clean(_read().get("avatar"))


static func _read() -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	return json.data
