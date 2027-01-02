class_name BuildHelp
extends RefCounted
## Status line hints of all map editor tools, put together from one scheme ([ToolKeys]), so the
## same key always carries the same words. [constant STEPS] says per tool and mode what a click
## does and which common actions apply; the pad line is the same for every tool.

## Common actions, by the letter used in [constant STEPS].
const COMMON := {
	"f": "Rechtsklick: fertig · Rücktaste: Punkt zurück",
	"t": "R: drehen",
	"d": "Entf: löschen",
	"n": "N: neu würfeln",
	"s": "N: glätten",
	"a": "F: ganze Karte",
	"g": "Alt: frei setzen",
}
## Tool → per mode [what the mouse does, letters of COMMON, what +/− changes ("" = nothing)].
const STEPS := {
	&"select": [["Klick: Haus oder Straße wählen · Ziehen: Karte schieben · V: Ansicht", "", ""]],
	&"street":
	[
		["Klick: Punkt", "f", "Höhe"],
		["Klick: Start, Ecke, Ende", "f", "Höhe"],
		["Klick: zwei Ecken", "f", "Abstand"],
		["Klick: Straßentyp ändern", "", ""],
		["Klick: Kreuzung greifen, ablegen", "f", ""],
		["Klick: Straße benennen", "", ""],
	],
	&"house": [["Klick: setzen", "tg", ""], ["Klick: Haus tauschen", "", ""]],
	&"district": [["Ziehen: Blöcke füllen", "n", ""]],
	&"green":
	[
		["Klick: setzen", "tg", ""],
		["Ziehen: malen", "", "Radius"],
		["Klick: Anfang und Ende", "", "Dichte"],
		["Ziehen: malen", "", "Radius"],
		["Klick: zwei Ecken", "a", "Dichte"],
	],
	&"terrain": [["Ziehen: formen", "", "Größe"]],
	&"water":
	[
		["Klick: Punkt", "f", "Breite"],
		["Klick: Mulde füllen", "", "Pegel"],
		["Klick: Punkt am Ufer", "f", "Krone"],
		["Klick: Punkt am Ufer", "f", "Krone"],
		["Klick: Ecke", "f", "Tiefe"],
		["Klick: zwei Punkte über das Tal", "", "Pegel"],
		["Klick: Stufe in den Fluss", "", "Stufe"],
		["Klick: Kante einer Kaimauer", "", ""],
	],
	&"zones":
	[
		["Klick: Punkt", "f", ""],
		["Ziehen: malen", "", "Radius"],
		["Klick: wählen · Ziehen: Punkt verschieben", "d", ""],
	],
	&"places": [["Klick: Marke setzen", "td", ""], ["Klick: Ecke", "ftd", ""]],
	&"start": [["Klick: Start setzen oder wählen", "td", ""]],
	&"stop": [["Klick: Haltepunkt an die Straße", "", ""]],
	&"metro":
	[
		["Klick: Bahnhof · Ziehen: verschieben", "td", "Länge"],
		["Klick oder ziehen: Strecke", "fsd", "Tiefe"],
		["Klick: Aufgang öffnen oder schließen", "", ""],
		["Klick: Bahnhof in die Linie oder heraus", "", ""],
	],
	&"demolish":
	[
		["Klick: abreißen · Ziehen: mehr davon", "", ""],
		["Klick: Haus · Ziehen: mehr davon", "", ""],
		["Klick: Straße abreißen", "", ""],
		["Ziehen: Grün entfernen", "", "Radius"],
		["Klick: Gewässer oder Bauwerk", "", ""],
		["Klick: Haltepunkt, Start, Ort oder Zone", "", ""],
		["Klick: Bahnhof oder Strecke der U-Bahn", "", ""],
	],
}
## Number of modes on Shift+digit where it is not the number of entries in [constant STEPS].
const MODE_COUNT := {&"terrain": 12, &"places": 6, &"start": 2}

## What A does per tool on the gamepad (the rest of the pad line is the same everywhere).
const PAD_ACTION := {
	&"select": "wählen",
	&"street": "Punkt setzen",
	&"house": "setzen",
	&"district": "Block füllen",
	&"green": "setzen",
	&"terrain": "formen",
	&"water": "Punkt / setzen",
	&"zones": "Punkt / malen",
	&"places": "Marke setzen",
	&"start": "Start setzen",
	&"stop": "Haltepunkt",
	&"metro": "setzen",
	&"demolish": "abreißen",
}
## Pad line in Xbox names ([PadGlyphs] shows the pad in use).
const PAD_LINE := "A: %s · B: zurück · X: rückgängig · LB/RB: Werkzeug · ↓: Leiste · Start: Karte"


static func pad_of(id: StringName) -> String:
	return PAD_LINE % str(PAD_ACTION.get(id, "–"))


## Hint of tool [param id] in mode [param mode] for mouse and keyboard.
static func text_of(id: StringName, mode: int = 0) -> String:
	var modes: Array = STEPS.get(id, [])
	if modes.is_empty():
		return ""
	var step: Array = modes[clampi(mode, 0, modes.size() - 1)]
	var parts: PackedStringArray = [step[0]]
	for letter: String in str(step[1]):
		parts.append(COMMON[letter])
	if not str(step[2]).is_empty():
		parts.append("+/−: %s" % step[2])
	var count := int(MODE_COUNT.get(id, modes.size()))
	if count > 1:
		parts.append("Umschalt+%s: Art" % ("1–%d" % count if count < 10 else "Zahl"))
	if id != &"select":
		parts.append("Esc: zurück")
	return " · ".join(parts)


## Preview image of a building model ("group/model"); null without an image.
static func thumb_of(key: String) -> Texture2D:
	if key.is_empty():
		return null
	var path := "res://assets/textures/building_thumbs/%s.png" % key.replace("/", "__")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
