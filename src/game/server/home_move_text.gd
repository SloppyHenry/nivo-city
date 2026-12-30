class_name HomeMoveText
extends RefCounted
## What [HomeMove] tells a player about their homes, in German and English. A server does not
## know the language of its players and says both; a single-player game uses its own.

const BOTH: Array[String] = ["de", "en"]
const HOUSE := {
	"de": "Dein Haus wurde umgebaut, du wohnst %s %s.",
	"en": "Your house was rebuilt, you %s live %s.",
}
const STILL := {"de": ["jetzt", "weiter"], "en": ["now", "still"]}
const BOUGHT := {
	"de":
	[
		"Eine deiner gekauften Wohnungen hat eine neue Adresse, Mieter und Preis bleiben.",
		"%d deiner gekauften Wohnungen haben neue Adressen, Mieter und Preise bleiben.",
	],
	"en":
	[
		"One of your flats has a new address, tenant and price stay the same.",
		"%d of your flats have new addresses, tenants and prices stay the same.",
	],
}
const GONE := {
	"de":
	[
		"Eine deiner Wohnungen gibt es nach einem Umbau nicht mehr.",
		"%d deiner Wohnungen gibt es nach einem Umbau nicht mehr.",
	],
	"en":
	[
		"One of your flats no longer exists after a rebuild.",
		"%d of your flats no longer exist after a rebuild.",
	],
}
const PAID := {
	"de": "Du bekommst den vollen Kaufpreis zurück, insgesamt %s.",
	"en": "You get the full price back, %s in total.",
}
const STORED := {
	"de": "Möbel im Möbellager: %d.",
	"en": "Furniture in your storage: %d.",
}


## Language of a single-player game.
static func own() -> Array[String]:
	return ["en" if TranslationServer.get_locale().to_lower().begins_with("en") else "de"]


## The short message for a player ("" if they only stand somewhere else).
static func moved(change: Dictionary, homes: Array[Dictionary], lang: String) -> String:
	var parts: PackedStringArray = []
	var house := str(change["heim"])
	if not house.is_empty():
		var word: String = STILL[lang][int(bool(change["verschoben"]))]
		parts.append(HOUSE[lang] % [word, _where(house, homes, lang)])
	var bought := int(change["gekauft"])
	if bought > 0:
		parts.append(_counted(BOUGHT[lang], bought))
	return " ".join(parts)


## About flats that no longer exist while no other was free ("" without any).
static func gone(change: Dictionary, lang: String) -> String:
	var count := int(change.get("abgeloest", 0))
	if count == 0:
		return ""
	var money := UiFormat.money(int(change["erstattung"]), lang)
	var out: String = _counted(GONE[lang], count) + " " + PAID[lang] % money
	var stored := int(change.get("eingelagert", 0))
	return out + (" " + STORED[lang] % stored if stored > 0 else "")


static func _counted(forms: Array, count: int) -> String:
	return str(forms[0]) if count == 1 else str(forms[1]) % count


## Readable place of [param house], e.g. "im Haus „Mt Wohn“ (Hochhausviertel)".
static func _where(house: String, homes: Array[Dictionary], lang: String) -> String:
	var key := house.get_slice("@", 0)
	var group := key.get_slice("/", 0)
	var area := str(FlatMarket.AREAS.get(group, group.capitalize()))
	var german := lang == "de"
	if homes.is_empty():
		return ("im Viertel %s" if german else "in the district %s") % area
	var model := key.get_slice("/", 1).capitalize()
	return ("im Haus „%s“ (%s)" if german else "in “%s” (%s)") % [model, area]
