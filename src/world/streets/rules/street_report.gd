class_name StreetReport
extends RefCounted
## Ergebnis einer Regelprüfung ([StreetChecker]): Verstöße mit Koordinaten,
## Zähler je Regel, Kennzahlen. Verstöße derselben Regel im selben 4-m-Feld
## zählen nur einmal.

## Regel-IDs mit kurzer Erklärung (Reihenfolge = Ausgabe).
const RULES := {
	"nicht_angebunden": "Straße hängt nicht am Straßennetz",
	"fast_angebunden": "Loses Ende knapp neben einer Straße, nicht angeschlossen",
	"bauplatz": "Zu wenig Platz für Häuser zwischen zwei Straßen (StreetRules.MIN_LOT_DEPTH)",
	"arm_angle": "Winkel zwischen zwei Armen kleiner als StreetRules.MIN_ARM_ANGLE_DEG",
	"curve_radius": "Kurvenradius kleiner als der Klassen-Mindestradius",
	"lead_in": "Arm ist innerhalb des Kreuzungsabzugs nicht gerade",
	"bend_node": "Knoten mit zwei Kanten gleicher Klasse (müsste Polylinie sein)",
	"taper": "Klassenwechsel ohne ausreichenden Übergang",
	"stub": "Stichkante kürzer als StreetRules.MIN_STUB",
	"triangulation": "Kreuzungsfläche ließ sich nicht triangulieren",
	"asphalt_overlap": "Asphalt überlappt Asphalt",
	"sidewalk_on_asphalt": "Gehweg liegt auf Asphalt",
	"curb_on_asphalt": "Kantstein liegt auf Asphalt",
	"sidewalk_overlap": "Gehweg überlappt Gehweg",
	"curb_overlap": "Kantstein überlappt Kantstein",
	"degenerate": "Entartetes Dreieck (Fläche ~ 0)",
	"facing": "Dreieck zeigt nach unten",
	"marking_off": "Markierung außerhalb des Asphalts",
	"plaza_overlap": "Pflaster überlappt Fahrbahn/Gehweg",
	"edge_step": "Rand springt am Übergang Kreuzung -> Straße (> StreetRules.MAX_EDGE_STEP)",
	"shard": "Schmale/spitze Flächenreste (Scherben)",
}
const CELL := 4.0

## Liste {"rule": String, "pos": Vector2, "msg": String}.
var violations: Array = []
## Regel-ID -> Anzahl (nur eindeutige Felder).
var counts: Dictionary = {}
## Kennzahlen (Knotentypen, Dreiecke, Verbünde ...).
var stats: Dictionary = {}
var _seen: Dictionary = {}


## Meldet einen Verstoß; Duplikate im selben Feld werden verworfen.
func add(rule: String, pos: Vector2, msg: String) -> void:
	var key := "%s:%d:%d" % [rule, floori(pos.x / CELL), floori(pos.y / CELL)]
	if _seen.has(key):
		return
	_seen[key] = true
	violations.append({"rule": rule, "pos": pos, "msg": msg})
	counts[rule] = int(counts.get(rule, 0)) + 1


## Gesamtzahl der Verstöße.
func total() -> int:
	return violations.size()


## Textbericht: Zähler je Regel, Kennzahlen und die ersten Verstöße je Regel.
func text(per_rule: int = 6) -> String:
	var lines: PackedStringArray = []
	lines.append("== Straßenregeln: %d Verstöße ==" % total())
	for rule: String in RULES:
		lines.append("%-20s %4d  %s" % [rule, int(counts.get(rule, 0)), RULES[rule]])
	for key: String in stats:
		lines.append("  %s: %s" % [key, str(stats[key])])
	for rule: String in RULES:
		var shown := 0
		for v: Dictionary in violations:
			if v["rule"] == rule and shown < per_rule:
				var p: Vector2 = v["pos"]
				lines.append("  [%s] (%.1f, %.1f) %s" % [rule, p.x, p.y, v["msg"]])
				shown += 1
	return "\n".join(lines)
