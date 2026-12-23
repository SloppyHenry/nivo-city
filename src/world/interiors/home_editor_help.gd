class_name HomeEditorHelp
extends RefCounted
## Status line hints of the apartment editor: per tool and step what the mouse and the keys
## do. "Taste: Wirkung" parts are joined by " · "; [KeyLine] shows the keys as caps.

const KEYS := {
	&"select":
	"Klick: wählen · Umschalt+Klick: dazu · Ziehen: verschieben · Alt+Ziehen: kopieren · Rahmen ziehen: mehrere",
	&"select_on":
	"Ziehen: verschieben · R: drehen · Strg+D: duplizieren · L: einlagern · Entf: verkaufen · Esc: abwählen",
	&"piece": "Karte unten wählen · Suche und Art-Chips filtern · Rechtsklick auf Karte: Favorit",
	&"piece_on":
	"Klick: setzen · R / Umschalt+R / Strg+Mausrad: drehen · Alt: frei · G: Raster · Esc: fertig",
	&"wall_on":
	"Klick: Wand anheften · Doppelklick / Rechtsklick: Kette beenden · Alt: frei · Esc: abbrechen",
	&"wall": "Klick: Startpunkt · Art unten wählen (hoch, halb, abreißen)",
	&"demolish": "Klick: eigene Wand weg · Klick auf Außenwand-Stück: Durchbruch · Esc: zurück",
	&"opening":
	"Klick an eine Wand: einsetzen · richtet sich an der nächsten Wand aus · Esc: fertig",
	&"flaeche": "Karte überfahren: Vorschau · Klick auf Karte: nehmen, dann Raum oder Wand wählen",
	&"flaeche_on":
	"Klick: Raum oder Wand kaufen · Umschalt+Klick: alle Wände des Raums · Esc: Karte weglegen",
	&"pipette": "Klick auf ein Möbel: Teil und Farbe übernehmen und weitersetzen",
	&"verkaufen":
	"Klick: verkaufen · Umschalt+Klick: einlagern · Rahmen ziehen: alles darin · Esc: zurück",
}
const PAD := {
	&"select": "A: wählen · B: zurück · LB/RB: Werkzeug · ↓: Leiste · LT/RT: Zoom",
	&"select_on": "A: absetzen · X: drehen · Y: verkaufen · B: abwählen · LB/RB: Werkzeug",
	&"piece": "↓: Karten · A: nehmen · B: zurück · LB/RB: Werkzeug",
	&"piece_on": "A: setzen · X: drehen · B: fertig · ↓: Karten · LB/RB: Werkzeug",
	&"wall_on": "A: Punkt · B: Kette beenden · LB/RB: Werkzeug",
	&"wall": "A: Startpunkt · ↓: Art · LB/RB: Werkzeug",
	&"demolish": "A: abreißen · B: zurück · LB/RB: Werkzeug",
	&"opening": "A: einsetzen · ↓: Karten · B: fertig · LB/RB: Werkzeug",
	&"flaeche": "↓: Karten · A: nehmen · B: zurück · LB/RB: Werkzeug",
	&"flaeche_on": "A: kaufen · ↓: Karten und Umfang · B: weglegen · LB/RB: Werkzeug",
	&"pipette": "A: übernehmen · B: zurück · LB/RB: Werkzeug",
	&"verkaufen": "A: verkaufen · B: zurück · LB/RB: Werkzeug",
}


static func keys_of(step: StringName) -> String:
	return str(KEYS.get(step, ""))


static func pad_of(step: StringName) -> String:
	return str(PAD.get(step, ""))
