class_name AvatarLabels
extends RefCounted
## Anzeigenamen (assets/models/menschen/namen.json, Entwurf über FreeLLMAPI, von Hand geprüft).

const CATEGORIES: Dictionary = {
	"koerper": "Körper",
	"kopf": "Kopf",
	"gesicht": "Gesicht",
	"haare": "Haare",
	"oberteil": "Oberteil",
	"jacke": "Jacke",
	"hose": "Hose",
	"schuhe": "Schuhe",
	"accessoires": "Accessoires",
}
const COLOR_NAMES: Dictionary = {
	"haut": "Hautton",
	"haar": "Haarfarbe",
	"oberteil": "Farbe",
	"unterteil": "Farbe",
	"jacke": "Farbe",
	"schuhe": "Farbe",
	"kopfbedeckung": "Kopfbedeckung",
	"gehaeuse": "Gehäuse",
	"neon": "Neon-Akzent",
	"gesicht": "Bildschirmfarbe",
}

static var _names: Dictionary = {}


static func option(slot: String, id: String) -> String:
	if _names.is_empty():
		var data: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://assets/models/menschen/namen.json")
		)
		_names = data if data is Dictionary else {"_": {}}
	if slot == "haare":
		var parts: PackedStringArray = id.rsplit("_", true, 1)
		if parts.size() == 2:
			var hair: String = option("frisur", parts[0])
			return (
				hair
				if parts[1] == "keine"
				else "%s + %s" % [hair, option("kopfbedeckung", parts[1])]
			)
	if slot == "kopfbedeckung" and id == "keine":
		return "Keine"
	return str((_names.get(slot, {}) as Dictionary).get(id, id.capitalize()))
