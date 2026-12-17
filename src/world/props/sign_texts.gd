class_name SignTexts
extends RefCounted
## Texts of the neon signs ([GraphSignPlanner]) per language.

## Texts for vertical signs (default: German).
const VERTICAL_TEXTS: PackedStringArray = [
	"RAMEN",
	"HOTEL",
	"BAR",
	"SUSHI",
	"TAXI",
	"CLUB",
	"NEON",
	"PIXEL",
	"DISCO",
	"KEBAB",
	"KINO",
	"NUDEL",
]
## English texts for vertical signs (same count as [constant VERTICAL_TEXTS]).
const VERTICAL_TEXTS_EN: PackedStringArray = [
	"RAMEN",
	"HOTEL",
	"BAR",
	"SUSHI",
	"TAXI",
	"CLUB",
	"NEON",
	"PIXEL",
	"DISCO",
	"DINER",
	"CINEMA",
	"NOODLE",
]
## Texts for vertical signs per language (same count per language for deterministic RNG).
const VERTICAL_TEXTS_BY_LANG: Dictionary = {
	"de": VERTICAL_TEXTS,
	"en": VERTICAL_TEXTS_EN,
}
## Texts for shop signs (default: German).
const SHOP_TEXTS: PackedStringArray = [
	"24/7",
	"SPIELHALLE",
	"KARAOKE",
	"CAFE",
	"VOXEL BAR",
	"IMBISS",
	"KIOSK",
	"TATTOO",
	"PIZZA",
	"LIVE",
]
## English texts for shop signs (same count as [constant SHOP_TEXTS]).
const SHOP_TEXTS_EN: PackedStringArray = [
	"24/7",
	"ARCADE",
	"KARAOKE",
	"CAFE",
	"VOXEL BAR",
	"NOODLES",
	"NEWSSTAND",
	"TATTOO",
	"PIZZA",
	"LIVE",
]
## Texts for shop signs per language (same count per language for deterministic RNG).
const SHOP_TEXTS_BY_LANG: Dictionary = {
	"de": SHOP_TEXTS,
	"en": SHOP_TEXTS_EN,
}


## Vertical sign texts for [param language], falling back to the default list.
static func vertical(language: String) -> PackedStringArray:
	return VERTICAL_TEXTS_BY_LANG.get(language, VERTICAL_TEXTS) as PackedStringArray


## Shop sign texts for [param language], falling back to the default list.
static func shop(language: String) -> PackedStringArray:
	return SHOP_TEXTS_BY_LANG.get(language, SHOP_TEXTS) as PackedStringArray
