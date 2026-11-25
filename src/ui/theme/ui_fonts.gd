class_name UiFonts
extends RefCounted
## Schriften der Oberfläche: IBM Plex Sans für Beschriftungen, Plex Mono für Werte und
## Tasten, die Pixelschrift nur für große Titel. Fehlt eine Datei, bleibt die Vorgabeschrift.

const SANS := "res://assets/fonts/IBMPlexSans-Regular.ttf"
const SANS_MEDIUM := "res://assets/fonts/IBMPlexSans-Medium.ttf"
const MONO := "res://assets/fonts/IBMPlexMono-Regular.ttf"
const MONO_MEDIUM := "res://assets/fonts/IBMPlexMono-Medium.ttf"
const TITLE := "res://assets/fonts/PressStart2P-Regular.ttf"

## Grundgröße in Pixeln des 640×360-Bezugsbilds (bei Skalierung 2 sind das 20 px im Fenster).
const SIZE := 10
const SIZE_SMALL := 9


static func sans() -> Font:
	return _load(SANS)


static func sans_medium() -> Font:
	return _load(SANS_MEDIUM)


static func mono() -> Font:
	return _load(MONO)


static func mono_medium() -> Font:
	return _load(MONO_MEDIUM)


static func title() -> Font:
	return _load(TITLE)


static func _load(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font
