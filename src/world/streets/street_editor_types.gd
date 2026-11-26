class_name StreetEditorTypes
extends RefCounted
## Wegearten und Straßentypen des Straßeneditors (`archiv/strassen_editor/STRASSENEDITOR.md`):
## Abbildung der Editor-Typen auf [enum StreetGraph.Class] und Stand im Generator.

## Kleinster Kurvenradius eines Gleises in m (Vorschau; Godot prüft Gleise noch nicht).
const TRACK_MIN_RADIUS := 150.0


## Wegearten: strasse, gleis, parkweg.
static func kinds() -> Array:
	return [
		{"id": "strasse", "label": "Straße", "classes": _names(StreetGraph.GRAPH_CLASSES)},
		{
			"id": "gleis",
			"label": "Bahntrasse",
			"classes": ["TRACK"],
			"min_curve_radius": TRACK_MIN_RADIUS,
			"width": 4.0,
			"priority": "vor Straßen und Häusern (vorgemerkt)",
			"reserved": ["crossings", "tunnel"],
		},
		{"id": "parkweg", "label": "Parkweg", "classes": _names(StreetOverrides.PARK_CLASSES)},
	]


## Straßentypen der Auswahl: Klassen, Spuren, Felder, Stand im Generator.
static func street_types() -> Array:
	var c := StreetGraph.Class
	return [
		_type(
			"autobahn",
			"Autobahn",
			[c.HIGHWAY],
			2,
			"ja (HIGHWAY ohne Gehweg; Anbindung nur über RAMP wird noch nicht geprüft)"
		),
		_type("stadt_einspurig", "Stadtstraße einspurig", [c.GRID, c.COLLECTOR, c.LANE], 1, "ja"),
		_type("stadt_mehrspurig", "Stadtstraße mehrspurig", [c.MAIN, c.BOULEVARD], 2, "ja"),
		_type("auffahrt", "Auffahrt", [c.RAMP], 1, "ja"),
		_type(
			"einbahn",
			"Einbahnstraße",
			[c.GRID, c.COLLECTOR, c.LANE],
			1,
			"nein: Feld oneway vorgemerkt, Spurnetz fährt beide Richtungen"
		),
		{
			"id": "kreisel",
			"label": "Kreisel",
			"element": "roundabout",
			"fields": ["center", "radius", "class"],
			"generator": "nein: vorgemerkt (es gibt nur runde Plätze)",
		},
	]


static func _type(
	id: String, label: String, classes: Array, lanes: int, generator: String
) -> Dictionary:
	return {
		"id": id,
		"label": label,
		"classes": _names(classes),
		"lanes_per_dir": lanes,
		"oneway": id == "einbahn",
		"sidewalk": id != "autobahn" and id != "auffahrt",
		"crosswalks": id != "autobahn" and id != "auffahrt",
		"generator": generator,
	}


static func _names(classes: Array) -> Array:
	var out: Array = []
	for cls: int in classes:
		out.append(StreetEditorExport.class_name_of(cls))
	return out
