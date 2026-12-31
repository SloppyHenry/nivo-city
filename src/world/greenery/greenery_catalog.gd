class_name GreeneryCatalog
extends RefCounted
## Catalog of the greenery editor: plants, furniture and decoration from
## `res://assets/models/` per category (tab). Keys like "baeume/linde".

const MODELS_DIR := "res://assets/models/"
## Tab -> list of whole groups ("baeume") or beginnings of keys ("props/poller_"). A model
## belongs to the first tab that names it.
const TABS: Dictionary = {
	"Bäume": ["baeume"],
	"Sträucher & Hecken":
	[
		"pflanzen/busch_",
		"pflanzen/strauch_",
		"pflanzen/formschnitt_",
		"pflanzen/hecke_",
		"buesche",
	],
	"Blumen & Wiese": ["pflanzen", "blumen", "gras"],
	"Möbel":
	[
		"props/parkbank_",
		"props/baumbank_",
		"props/picknicktisch",
		"props/muelleimer_",
		"props/fahrradstaender_",
		"props/poller_",
		"props/hydrant",
		"props/parklaterne",
		"props/litfasssaeule",
		"props/bushaltestelle",
		"props/briefkasten",
		"props/stromkasten",
		"props/ampel",
		"props/trinkbrunnen",
		"props/infotafel_",
		"props/wegweiser_",
		"strasse/telefonzelle",
		"kleinkram/getraenkeautomat",
		"kleinkram/snackautomat",
	],
	"Parken":
	[
		"props/parkschranke",
		"props/parkscheinautomat",
		"props/lkw_terminal",
		"props/e_ladesaeule",
		"props/parkschild_",
		"props/parkanzeige_",
		"props/spursignal_",
		"strasse/schild_parken",
		"props/radstopper",
		"props/flutlichtmast",
		"props/trafostation",
	],
	"Laternen & Schilder":
	[
		"strasse/strassenlaterne",
		"strasse/doppellaterne",
		"strasse/laterne_",
		"strasse/schild_",
		"strasse/strassenschild",
		"strasse/fussgaengerampel",
		"strasse/gully",
		"strasse/kanaldeckel_dampf",
	],
	"Bildschirme": ["bildschirme"],
	"Zäune & Garten":
	[
		"props/gitterzaun_",
		"props/metallzaun_",
		"props/lattenzaun_",
		"props/naturzaun",
		"props/steinmauer_",
		"garten",
	],
	"Baustelle": ["props/bauzaun_", "props/baustelle_", "baustelle"],
	"Deko":
	[
		"park/rutsche",
		"park/schaukel",
		"park/wippe",
		"park",
		"props",
		"plaetze",
		"kleinkram",
	],
}


## Tab -> Array[String] of the existing keys (missing GLBs are dropped).
static func tabs() -> Dictionary:
	var out := {}
	var used := {}
	for tab: String in TABS:
		var keys: Array[String] = []
		for entry: String in TABS[tab]:
			for key: String in _expand(entry):
				if not used.has(key):
					used[key] = true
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
	var group := entry.get_slice("/", 0)
	var start := entry if entry.contains("/") else entry + "/"
	if entry == ScreenBoards.GROUP.trim_suffix("/"):
		return ScreenBoards.all_keys()
	var dir := MODELS_DIR + group
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file: String in DirAccess.get_files_at(dir):
		var name := file.trim_suffix(".import")
		if name.ends_with(".glb"):
			var key := group + "/" + name.get_basename()
			if key.begins_with(start) and TreeModels.offered(key) and not out.has(key):
				out.append(key)
	out.sort()
	return out


## Anzeigename: "baeume/strassenbaum" -> "Strassenbaum".
static func label_of(key: String) -> String:
	if ScreenBoards.is_board(key):
		return (
			"%s %s" % [ModelForms.name_of(ModelForms.form_of(key)), ModelForms.version_label(key)]
		)
	return key.get_slice("/", 1).replace("_", " ").capitalize()
