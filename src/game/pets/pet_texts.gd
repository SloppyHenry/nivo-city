class_name PetTexts
extends RefCounted
## Texts of the pet screens ([PetPanel], hints): one line per pet, adoption choice, places.

const PLACE := {"daheim": "zu Hause", "dabei": "dabei"}
const OUTSIDE := "im Hof vor dem Haus"
const MODES := {"leine": "an der Leine", "frei": "läuft frei mit", "schulter": "auf der Schulter"}


## One line for a pet of [method PetRules.view].
static func pet_line(pet: Dictionary) -> String:
	var place := str(PLACE.get(str(pet.get("ort", "")), ""))
	if place == PLACE["daheim"] and not bool(pet.get("wohnung", true)):
		place = OUTSIDE
	return (
		"%s · %s · %s · %s"
		% [
			str(pet.get("name", "")),
			str(pet.get("art_name", "")),
			str(PetRules.MOODS.get(str(pet.get("laune", "")), "")),
			place,
		]
	)


## Needs as bars: hunger and affection in percent.
static func needs_line(pet: Dictionary) -> String:
	var hunger := roundi(float(pet.get("hunger", 0.0)))
	var love := roundi(float(pet.get("zuneigung", 0.0)))
	return "Hunger %s %d %%   Zuneigung %s %d %%" % [_bar(hunger), hunger, _bar(love), love]


## The kind on offer: "Katze · 300 CR · an der Leine".
static func kind_line(kind: Dictionary) -> String:
	var mode := str(MODES.get(str(kind.get("mitnahme", "")), ""))
	var home := "" if bool(kind.get("wohnung", true)) else " · wohnt im Hof"
	return (
		"%s · %s · %s%s"
		% [str(kind.get("name", "")), UiFormat.money(int(kind.get("preis", 0))), mode, home]
	)


## Count of [param item] in section `leben`.
static func count(life: Dictionary, item: String) -> int:
	for entry: Variant in life.get("inventar", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == item:
			return int(entry.get("anzahl", 0))
	return 0


static func _bar(percent: int) -> String:
	var full := clampi(roundi(percent / 20.0), 0, 5)
	return "▮".repeat(full) + "▯".repeat(5 - full)
