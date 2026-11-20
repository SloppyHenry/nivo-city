class_name GreeneryCatalog
extends RefCounted
## Katalog des Bepflanzungs-Editors: Pflanzen, Möbel und Deko aus
## `res://assets/models/` je Kategorie (Tab). Keys wie "baeume/linde".

const MODELS_DIR := "res://assets/models/"
## Tab -> Liste aus ganzen Gruppen ("baeume") oder einzelnen Keys ("strasse/poller").
const TABS: Dictionary = {
	"Bäume": ["baeume"],
	"Sträucher & Hecken": ["buesche"],
	"Blumen & Wiese": ["blumen", "gras"],
	"Möbel":
	[
		"strasse/parkbank",
		"strasse/muelleimer",
		"strasse/fahrradstaender",
		"strasse/poller",
		"strasse/hydrant",
		"strasse/laterne_alt",
		"strasse/doppellaterne",
		"strasse/litfasssaeule",
		"strasse/telefonzelle",
		"strasse/bushaltestelle",
		"park/picknicktisch",
		"park/trinkbrunnen",
	],
	"Deko":
	[
		"park/pavillon",
		"park/rutsche",
		"park/sandkasten",
		"park/schaukel",
		"park/tischtennis",
		"park/wippe",
		"plaetze",
	],
}


## Tab -> Array[String] der vorhandenen Keys (fehlende GLBs fallen weg).
static func tabs() -> Dictionary:
	var out := {}
	for tab: String in TABS:
		var keys: Array[String] = []
		for entry: String in TABS[tab]:
			for key: String in _expand(entry):
				if not keys.has(key):
					keys.append(key)
		out[tab] = keys
	return out


## Alle Keys aller Tabs.
static func all_keys() -> Array[String]:
	var out: Array[String] = []
	var t := tabs()
	for tab: String in t:
		for key: String in t[tab]:
			if not out.has(key):
				out.append(key)
	return out


static func _expand(entry: String) -> Array[String]:
	var out: Array[String] = []
	if entry.contains("/"):
		if ResourceLoader.exists(MODELS_DIR + entry + ".glb"):
			out.append(entry)
		return out
	var dir := MODELS_DIR + entry
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file: String in DirAccess.get_files_at(dir):
		var name := file.trim_suffix(".import")
		if name.ends_with(".glb"):
			var key := entry + "/" + name.get_basename()
			if not out.has(key):
				out.append(key)
	out.sort()
	return out


## Anzeigename: "baeume/strassenbaum" -> "Strassenbaum".
static func label_of(key: String) -> String:
	return key.get_slice("/", 1).replace("_", " ").capitalize()
