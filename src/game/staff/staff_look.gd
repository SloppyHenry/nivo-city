class_name StaffLook
extends RefCounted
## The clothes of the people who work somewhere ([StaffPlan]), by the word `dress` in their
## list. The person inside is drawn by lot from the key, so everybody sees the same one.

const NAVY := Color("1d2742")
const OVERALL := Color("35527a")
const PROTECT := Color("e6e2d2")
const HELMET := Color("e8b52c")
const TROUSERS := Color("2b2f38")
const APRON := Color("ece8dd")
## dress -> {outfit (without _m/_f), one (a single body for all), hat, hut (its color),
## top, bottom, jacket}; what is missing stays by lot.
const DRESS: Dictionary = {
	"white":
	{
		"outfit": "doctor",
		"hat": "cap",
		"hut": NeonPalette.CITY_MOON,
		"top": NeonPalette.CITY_MOON,
		"bottom": NeonPalette.CITY_MOON,
		"jacket": NeonPalette.CITY_MOON,
	},
	"blue":
	{
		"outfit": "soldier",
		"hat": "bauhelm",
		"hut": HELMET,
		"top": OVERALL,
		"bottom": OVERALL,
		"jacket": OVERALL,
	},
	"protect":
	{
		"outfit": "neopren_lang",
		"one": true,
		"hat": "cap",
		"hut": HELMET,
		"top": PROTECT,
		"bottom": PROTECT,
		"jacket": PROTECT,
	},
	"guard":
	{
		"outfit": "suit",
		"hat": "polizeimuetze",
		"hut": NAVY,
		"top": NAVY,
		"bottom": NAVY,
		"jacket": NAVY,
	},
	"cook":
	{
		"outfit": "chef",
		"hat": "kochmuetze",
		"hut": APRON,
		"top": APRON,
		"bottom": TROUSERS,
		"jacket": APRON
	},
	"suit": {"outfit": "suit"},
	"office": {"outfit": "casual2"},
}


## Person [param key] in the clothes [param dress].
static func of(key: String, dress: String) -> CitizenProfile:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var out := CitizenProfileGenerator.generate(rng)
	out.accessory = CitizenProfile.Accessory.NONE
	var wear: Dictionary = DRESS.get(dress, {})
	if wear.is_empty():
		return out
	var form := "_f" if rng.randf() < 0.5 else "_m"
	out.outfit = str(wear["outfit"]) + ("" if wear.get("one", false) else form)
	out.hat = str(wear.get("hat", ""))
	out.top_color = wear.get("top", out.top_color)
	out.bottom_color = wear.get("bottom", out.bottom_color)
	out.jacket_color = wear.get("jacket", out.jacket_color)
	out.hat_color = wear.get("hut", out.hat_color)
	return out
