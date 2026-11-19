class_name StreetFurniturePlanner
extends RefCounted
## Bauplan und Regeln der Straßenmöbel (A1.3): Typen, Chancen je Dichte,
## Abstände. Verteilt werden sie vom [GraphFurniturePlanner] (E4).


## Ein Möbelstück: GLB-Name, Fußpunkt und Blickrichtung (zur Straße).
class FurnitureSpec:
	extends RefCounted
	## GLB-Dateiname ohne Endung, z. B. "parkbank".
	var prop: String = ""
	## Fußpunkt auf dem Gehweg.
	var position: Vector3 = Vector3.ZERO
	## Richtung, in die die Schauseite (lokal -Z) zeigt: zur Fahrbahn.
	var facing: Vector3 = Vector3(0.0, 0.0, -1.0)


## Dichte-Stufen der Tabelle [method density_props].
enum Density { DENSE, SPARSE }

## Mindestabstand zu Laternen und Ampeln.
const LIGHT_CLEARANCE: float = 3.0
## Schrittweite entlang einer Kante; je Schritt höchstens ein Möbel
## (sonst explodiert die Zahl der GLB-Instanzen, A1.4).
const PROP_STEP: float = 7.0
## Verkehrszeichen-Varianten für den Typ "schild".
const SIGN_VARIANTS: PackedStringArray = [
	"schild_stop", "schild_tempo30", "schild_vorfahrt", "schild_parken"
]


## Chance je Möbel und Schritt je Dichte: {Density: {prop: chance}}. Die
## erste bestandene Chance gewinnt (Reihenfolge der Tabelle).
static func density_props() -> Dictionary:
	return {
		Density.DENSE:
		{
			"parkbank": 0.30,
			"muelleimer": 0.30,
			"hydrant": 0.10,
			"poller": 0.25,
			"fahrradstaender": 0.15,
			"parkautomat": 0.20,
			"schild": 0.25,
			"strassenschild": 0.12,
			"bushaltestelle": 0.05,
			"telefonzelle": 0.06,
			"litfasssaeule": 0.10,
			"ladesaeule": 0.12,
		},
		Density.SPARSE:
		{
			"parkbank": 0.20,
			"muelleimer": 0.20,
			"poller": 0.20,
			"schild": 0.15,
			"strassenschild": 0.12,
			"bushaltestelle": 0.04,
		},
	}
