class_name BlockTrees
extends RefCounted
## Block trees (`neonpixel-blockbaeume`): one model per form and version, key
## "baeume/<form>_<version>". The map editor shows one card per form and offers its versions
## beside it ([TreeStyleRow]).

const GROUP := "baeume/"
## Version -> label, in display order.
const STYLES: Dictionary = {
	"gruen": "Grün",
	"gelb": "Gelb",
	"orange": "Orange",
	"rosa": "Rosa",
	"dunkelrot": "Dunkelrot",
	"winter": "Verschneit",
	"kahl": "Kahl",
	"neon_laub": "Neon-Laub",
	"neon_holz": "Neon-Holz",
}
const FIRST := "gruen"
## Short card names of the forms whose file name would be cut off on a card.
const NAMES: Dictionary = {
	"baeume/stufenbaum_breit": "Stufen breit",
	"baeume/stufenbaum_mittel": "Stufen mittel",
	"baeume/stufenbaum_schmal": "Stufen schmal",
	"baeume/stufenbaum_breit_luft": "Luftig breit",
	"baeume/stufenbaum_mittel_luft": "Luftig mittel",
	"baeume/stufenbaum_schmal_luft": "Luftig schmal",
	"baeume/palme_glatt_hoch": "Palme hoch",
	"baeume/palme_glatt_bogen": "Palme Bogen",
	"baeume/palme_glatt_schwung": "Palme S-Form",
	"baeume/palme_glatt_klein": "Palme klein",
	"baeume/palme_fieder_hoch": "Fieder hoch",
	"baeume/palme_fieder_bogen": "Fieder Bogen",
	"baeume/palme_fieder_gerade": "Fieder gerade",
	"baeume/palme_fieder_mittel": "Fieder mittel",
	"baeume/palme_fieder_klein": "Fieder klein",
	"baeume/palme_fieder_doppel": "Fieder doppelt",
}


## Version of [param key]; "" if it is no block tree.
static func style_of(key: String) -> String:
	if key.begins_with(GROUP) and not TreeModels.REPLACED.has(key):
		for style: String in STYLES:
			if key.ends_with("_" + style):
				return style
	return ""


## Form of [param key] without its version ("baeume/turmbaum"); "" if it is no block tree.
static func form_of(key: String) -> String:
	var style := style_of(key)
	return "" if style.is_empty() else key.trim_suffix("_" + style)


## Version of [param form] that stands for it as long as none is chosen.
static func first_of(form: String) -> String:
	return "%s_%s" % [form, FIRST]


## Existing versions of [param form] in display order.
static func versions(form: String) -> Array[String]:
	var out: Array[String] = []
	for style: String in STYLES:
		var key := "%s_%s" % [form, style]
		if BuildingAssets.exists(key):
			out.append(key)
	return out
