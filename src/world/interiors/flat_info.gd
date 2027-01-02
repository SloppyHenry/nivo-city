class_name FlatInfo
extends RefCounted
## What a player sees at an apartment door: the offer from Rust (cut, price, NPC living
## there) merged with the server's state of the house (which player owns it, tenant, own use),
## and the hint texts with the possible actions.

const NATIVE := &"InteriorPlanNative"
## Owner kinds.
const NPC := "npc"
const MINE := "ich"
const OTHER := "spieler"


## {adresse, name, zimmer, flaeche, preis, miete, wer (npc/ich/spieler), besitzer,
## stand, mieter, bis}. [house_flats]: the server's `wohnungen` of the house.
static func of(address: String, house_flats: Dictionary, my_id: String) -> Dictionary:
	var out: Dictionary = {}
	if ClassDB.class_exists(NATIVE):
		out = ClassDB.class_call_static(NATIVE, &"flat_offer", address)
	out["adresse"] = address
	var sold: Variant = house_flats.get(address)
	if sold is Dictionary:
		var d := sold as Dictionary
		out["wer"] = MINE if str(d.get("besitzer_id", "")) == my_id else OTHER
		out["besitzer"] = str(d.get("besitzer", ""))
		out["besitzer_id"] = str(d.get("besitzer_id", ""))
		out["stand"] = str(d.get("stand", ""))
		out["mieter"] = str(d.get("mieter", ""))
		out["bis"] = int(d.get("bis", 0))
		if d.has("preis"):
			out["preis"] = int(d["preis"])
			out["miete"] = int(d.get("miete", 0))
	else:
		out["wer"] = NPC
	return out


## Colour of the number plate of apartment [param address]: free, own or somebody else's.
static func plate(house_flats: Dictionary, address: String, my_id: String) -> Color:
	if not house_flats.has(address):
		return NeonPalette.NEON_CYAN
	var owner_id := str((house_flats[address] as Dictionary).get("besitzer_id", ""))
	return NeonPalette.NEON_GREEN if owner_id == my_id else NeonPalette.NEON_PINK


## May the player walk in? NPC homes can be viewed, own ones once nobody else lives there;
## houses that are only sold whole are open to everybody.
static func can_enter(info: Dictionary) -> bool:
	if info.has("schloss"):  # the server decides
		return not info["schloss"]
	if FlatDoors.is_whole(str(info.get("adresse", ""))):
		return true
	match str(info.get("wer", NPC)):
		NPC:
			return bool(info.get("zu_verkaufen", true))
		MINE:
			return str(info.get("stand", "")) in ["selbst", "leer"]
	return false


## Main action on key E: {aktion, text}; {} if none.
static func main_action(info: Dictionary) -> Dictionary:
	if info.get("wer") == NPC and bool(info.get("zu_verkaufen", true)):
		return {
			"aktion": "kaufen", "text": "Kaufen (%s)" % UiFormat.money(int(info.get("preis", 0)))
		}
	if info.get("wer") != MINE:
		return {}
	match str(info.get("stand", "")):
		"vermietet":
			return {"aktion": "eigenbedarf", "text": "Eigenbedarf anmelden"}
		"kuendigung":
			return {"aktion": "vermieten", "text": "Kündigung zurücknehmen"}
	return {
		"aktion": "vermieten",
		"text": "Vermieten (%s/h)" % UiFormat.money(int(info.get("miete", 0)))
	}


## One line about the apartment: cut, size and who lives there.
static func summary(info: Dictionary, unit: String, now: int) -> String:
	var line := (
		"%s · %s · %d m²"
		% [
			"Haus" if unit.begins_with("0.") else "Wohnung " + unit,
			info.get("name", ""),
			int(info.get("flaeche", 0))
		]
	)
	match str(info.get("wer", NPC)):
		NPC:
			match str(info.get("stand", "")):
				"leer":
					line += "\nsteht leer, Eigentümer: %s" % info.get("besitzer", "")
				"vermietet":
					line += (
						"\nMieter: %s, Eigentümer: %s" % [info.get("mieter"), info.get("besitzer")]
					)
				_:
					line += "\nbewohnt von %s (nicht zu verkaufen)" % info.get("besitzer", "")
		OTHER:
			line += "\ngehört %s" % info.get("besitzer", "")
		MINE:
			line += "\ndeine Wohnung"
			match str(info.get("stand", "")):
				"vermietet":
					line += ", vermietet an %s" % info.get("mieter", "")
				"kuendigung":
					var left := maxi(int(info.get("bis", 0)) - now, 0) / 60 + 1
					line += ", %s zieht in %d min aus" % [info.get("mieter", ""), left]
				"leer":
					line += ", leer"
	return line


## Hint for the keyboard and the pad at a door ([param inside]: from the apartment).
static func hint(info: Dictionary, unit: String, inside: bool, now: int) -> Array[String]:
	var keys: PackedStringArray = []
	var pad: PackedStringArray = []
	if inside:
		keys.append("F: %s verlassen" % ("Haus" if unit.begins_with("0.") else "Wohnung"))
		pad.append("X: %s verlassen" % ("Haus" if unit.begins_with("0.") else "Wohnung"))
	elif can_enter(info):
		var for_sale: bool = info.get("wer") == NPC and bool(info.get("zu_verkaufen", true))
		var verb := "Besichtigen" if for_sale else "Betreten"
		keys.append("F: " + verb)
		pad.append("X: " + verb)
	var act := main_action(info)
	if not act.is_empty():
		keys.append("E: " + str(act["text"]))
	if info.get("wer") == MINE:
		keys.append("R: Verkaufen (%s)" % UiFormat.money(int(info.get("preis", 0)) * 9 / 10))
	var head := summary(info, unit, now)
	if not inside and bool(info.get("schloss", false)):
		head += "\n" + DoorLocks.text()
	var out: Array[String] = [
		head + ("\n" + " · ".join(keys) if not keys.is_empty() else ""),
		head + ("\n" + " · ".join(pad) if not pad.is_empty() else ""),
	]
	return out
