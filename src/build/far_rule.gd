class_name FarRule
extends RefCounted
## Wann die Bau-Kamera in die Fernstufe wechselt (Kleinzeug aus, Gebäude als Kachel-Klötze).
## Mit Spielraum (Hysterese), damit es an der Grenze nicht flackert. Rein.

## Ab dieser Kamerahöhe (m) beginnt die Fernstufe.
const ENTER_HEIGHT := 450.0
## Unter dieser Höhe (m) endet sie wieder.
const EXIT_HEIGHT := 400.0


## Neue Stufe aus Höhe [height] und bisheriger Stufe [was_far].
static func is_far(height: float, was_far: bool) -> bool:
	if was_far:
		return height > EXIT_HEIGHT
	return height >= ENTER_HEIGHT


## Ab dieser Kamerahöhe (m) zeigt die Bau-Ansicht die Straßen-Kacheln.
const STREETS_ENTER := 150.0
## Darunter (m) wieder die echten Straßen.
const STREETS_EXIT := 120.0


## Straßen-Kacheln an/aus mit Spielraum.
static func streets_far(height: float, was_far: bool) -> bool:
	if was_far:
		return height > STREETS_EXIT
	return height >= STREETS_ENTER
