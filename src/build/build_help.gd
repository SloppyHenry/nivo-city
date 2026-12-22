class_name BuildHelp
extends RefCounted
## One-line operating hint per build tool for the status line: what a click, a drag and
## the keys do. Sub-modes of a tool sit on Shift+digit (plain digits choose the tool).

const TEXTS := {
	&"select":
	"Klick: Haus oder Straße wählen · Ziehen: Karte schieben · Mausrad: Zoom · V: Ansicht",
	&"street":
	(
		"Klick: Punkt · Rechtsklick: Ende · Umschalt+1–5: Form · Bild auf/ab: Höhe des"
		+ " nächsten Punkts (darüber Brücke, darunter Tunnel) · O: Untergrund · Esc: abbrechen"
	),
	&"house": "Karte unten wählen · Klick: setzen an der Straße · R: drehen · Alt: frei setzen",
	&"district": "Viertel unten wählen · Klick in einen Block oder an der Straße ziehen · N: neu",
	&"green":
	"Ziehen: malen · Umschalt+1–6: Einzeln, Pinsel, Radierer, Linie, Bewuchs, Fläche, F: Karte",
	&"terrain": "Ziehen: formen · Umschalt+Ziffer: Pinselart · Erzeugen baut eine Landschaft",
	&"water": "Fluss: Klick setzt Punkte, Enter fertig · See: Klick in Mulde · Umschalt+1–3",
	&"zones":
	(
		"Vieleck: Klick setzt Punkte, Enter fertig · Pinsel: ziehen · Bearbeiten: Punkt ziehen,"
		+ " Entf löscht · Umschalt+1–3"
	),
	&"places": "Art unten wählen · Klick: Marke setzen · Flächen: Punkte, Enter fertig",
	&"start":
	(
		"Klick auf eine Straße: Start · „Weiterer Start“ setzt zusätzliche · Klick auf"
		+ " eine Marke wählt sie"
	),
	&"stop": "Art unten wählen · Klick neben eine Straße: Haltestelle · Klick auf Marke: weg",
	&"demolish": "Klick auf Haus oder Straße: entfernen · freie Stelle im Block: Block leeren",
}

## What A does per tool on the gamepad (the rest of the pad line is the same everywhere).
const PAD_ACTION := {
	&"select": "wählen",
	&"street": "Punkt setzen",
	&"house": "setzen",
	&"district": "Block füllen",
	&"green": "setzen",
	&"terrain": "formen",
	&"zones": "Punkt / malen",
	&"places": "Marke setzen",
	&"start": "Start setzen",
	&"stop": "Haltestelle",
	&"demolish": "abreißen",
}
## Pad line in Xbox names ([PadGlyphs] shows the pad in use).
const PAD_LINE := "A: %s · B: zurück · LB/RB: Werkzeug · ↓: Leiste · Start: Karte, Ansicht · L3: Übersicht"


static func pad_of(id: StringName) -> String:
	return PAD_LINE % str(PAD_ACTION.get(id, "–"))


static func text_of(id: StringName) -> String:
	return str(TEXTS.get(id, ""))


## Preview image of a building model ("group/model"); null without an image.
static func thumb_of(key: String) -> Texture2D:
	if key.is_empty():
		return null
	var path := "res://assets/textures/building_thumbs/%s.png" % key.replace("/", "__")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
