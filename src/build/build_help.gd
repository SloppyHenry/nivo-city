class_name BuildHelp
extends RefCounted
## Short instructions per build tool for the side panel: what it does and when it works.

const TEXTS := {
	&"select":
	[
		"Klicke ein Haus oder eine Straße an: Werkzeug und Element werden unten gewählt.",
	],
	&"start":
	[
		"Klicke auf eine befahrbare Straße. Dort startet das Spiel.",
	],
	&"stop":
	[
		"Taxistand oder Bushaltestelle unten wählen und neben eine Straße klicken: ",
		"die Haltestelle kommt an diese Straßenseite. Klick auf eine Markierung entfernt sie. ",
		"Ohne markierte Taxistände verteilt das Spiel sie selbst.",
	],
	&"street":
	[
		"Art und Typ unten wählen (Tasten 1–6). Klicken setzt Punkte, ",
		"Rechtsklick beendet. Häuser entstehen nur in ganz umschlossenen Blöcken.",
	],
	&"district":
	[
		"Füllt Blöcke, die ganz von Straßen umschlossen sind, oder einen ",
		"Streifen entlang einer Straße. Viertel unten wählen, dann klicken ",
		"oder an der Straße entlang ziehen. N würfelt neu.",
	],
	&"house":
	[
		"Modell unten wählen. Klicken setzt es an die nächste Straße. ",
		"R dreht, Alt setzt frei.",
	],
	&"green":
	[
		"1 Einzeln, 2 Pinsel, 3 Entfernen. Vorlage oder einzelnes Objekt unten wählen.",
	],
	&"terrain":
	[
		"Pinsel unten wählen und mit gedrückter Maus malen. ",
		"„Erzeugen“ baut eine ganze Landschaft.",
	],
	&"water":
	[
		"Fluss: Punkte klicken, Enter fertig. ",
		"See: in eine Mulde klicken, Pegel einstellen.",
	],
	&"demolish":
	[
		"Haus anklicken entfernt es, freie Stelle im Block leert den Block. ",
		"Straßen: Werkzeug Straße → „Abriss“.",
	],
}


static func text_of(id: StringName) -> String:
	return "".join(PackedStringArray(TEXTS.get(id, []) as Array))


## Preview image of a building model ("group/model"); null without an image.
static func thumb_of(key: String) -> Texture2D:
	if key.is_empty():
		return null
	var path := "res://assets/textures/building_thumbs/%s.png" % key.replace("/", "__")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
