class_name HomeEditorHelp
extends RefCounted
## Status line hints of the apartment editor: per tool and step what the mouse and the keys
## do. "Taste: Wirkung" parts are joined by " · "; [method markup] lights the keys.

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
	&"flaeche": "Karte überfahren: Vorschau im Raum · Klick auf Karte: kaufen",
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
	&"flaeche": "↓: Karten · A: kaufen · B: zurück · LB/RB: Werkzeug",
	&"pipette": "A: übernehmen · B: zurück · LB/RB: Werkzeug",
	&"verkaufen": "A: verkaufen · B: zurück · LB/RB: Werkzeug",
}


static func keys_of(step: StringName) -> String:
	return str(KEYS.get(step, ""))


static func pad_of(step: StringName) -> String:
	return str(PAD.get(step, ""))


## BBCode with lit keys: in every " · " part the text before the first ": " is the key;
## [param warn] comes first in red.
static func markup(text: String, warn: String = "") -> String:
	var parts: Array[String] = []
	if not warn.is_empty():
		var red := NeonPalette.SIGNAL_RED.to_html(false)
		parts.append("[b][color=#%s]%s[/color][/b]" % [red, warn.replace("[", "[lb]")])
	for part: String in text.split(" · "):
		var at := part.find(": ")
		var safe := part.replace("[", "[lb]")
		if at <= 0:
			parts.append(safe)
			continue
		var key := safe.substr(0, safe.find(": "))
		var rest := safe.substr(safe.find(": ") + 2)
		parts.append("[b][color=#%s]%s[/color][/b] %s" % [_key_hex(), key, rest])
	return _join(parts)


static func _join(parts: Array[String]) -> String:
	return ("  [color=#%s]·[/color]  " % _dot_hex()).join(parts)


static func _key_hex() -> String:
	return NeonPalette.NEON_CYAN.to_html(false)


static func _dot_hex() -> String:
	return NeonPalette.SCHEME_VIOLET_COOL.to_html(false)
