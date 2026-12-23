class_name LicenseRegister
extends RefCounted
## Contents of the page "Mitwirkende & Lizenzen": reads the credit files of the game package
## and hands them to Rust (`LizenzenNative`, native/rust/src/lizenzen), which builds the
## sections. License texts are looked up by the references it returns.

const NATIVE := &"LizenzenNative"
const CREDITS := "res://assets/CREDITS.md"
const AUDIO := "res://assets/audio/CREDITS.toml"
const MUSIC := "res://resources/musik/katalog.json"
const RUST := "res://resources/lizenzen/rust_pakete.json"
const PROJECT := "res://LICENSE"

static var _rust_texts: Array = []


## [{id, titel, gruppen: [{titel, eintraege: [{werk, urheber, lizenz, lizenz_url, quelle,
## aenderungen, texte}]}]}]; empty without the library.
static func sections() -> Array:
	if not ClassDB.class_exists(NATIVE):
		return []
	var raw: Variant = ClassDB.class_call_static(NATIVE, &"register", sources())
	var parsed: Variant = JSON.parse_string(str(raw)) if not str(raw).is_empty() else null
	return parsed if parsed is Array else []


## Missing or unusable credits for [param files] (paths below `assets/`), in German.
static func problems(files: PackedStringArray) -> PackedStringArray:
	return ClassDB.class_call_static(NATIVE, &"problems", sources(), files)


## The source files as the JSON text that Rust expects.
static func sources() -> String:
	var data := {
		"credits_md": FileAccess.get_file_as_string(CREDITS),
		"audio_toml": FileAccess.get_file_as_string(AUDIO),
		"katalog": FileAccess.get_file_as_string(MUSIC),
		"rust": FileAccess.get_file_as_string(RUST),
		"projekt": FileAccess.get_file_as_string(PROJECT),
		"engine": _engine(),
	}
	return JSON.stringify(data)


## Version and bundled libraries of the engine.
static func _engine() -> Dictionary:
	var version := Engine.get_version_info()
	var parts: Array[Dictionary] = []
	for component: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in component["parts"]:
			(
				parts
				. append(
					{
						"name": component["name"],
						"urheber": part["copyright"],
						"lizenz": part["license"],
					}
				)
			)
	return {
		"version": "%d.%d" % [version["major"], version["minor"]],
		"lizenzen": Engine.get_license_info().keys(),
		"teile": parts,
	}


## Full license text for the references of an entry, one after the other.
static func text(references: Array) -> String:
	var out := PackedStringArray()
	for reference: String in references:
		out.append(_one_text(reference).strip_edges())
	return ("\n\n%s\n\n" % "–".repeat(24)).join(out)


static func _one_text(reference: String) -> String:
	var key := reference.get_slice(":", 1)
	match reference.get_slice(":", 0):
		"godot":
			return Engine.get_license_text()
		"engine":
			return str(Engine.get_license_info().get(key, ""))
		"datei":
			return FileAccess.get_file_as_string("res://" + key)
		"rust":
			if _rust_texts.is_empty():
				var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUST))
				_rust_texts = (data as Dictionary).get("texte", []) if data is Dictionary else []
			var index := int(key)
			return str(_rust_texts[index]) if index < _rust_texts.size() else ""
	return ""
