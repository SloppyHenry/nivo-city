class_name MapCheckText
extends RefCounted
## Ids, severity and German one-liners of the map check findings. The kind numbers are
## those of the native check (`native/rust/src/map_check/input.rs`, enum `Kind`).

## Per kind: id, severity, text (placeholders get the values a and b of the finding).
const KINDS: Array = [
	[&"lose_enden", &"hinweis", "Loses Straßenende ohne Anschluss."],
	[&"getrennte_teile", &"fehler", "Netzteil mit %d Abschnitt(en) hängt nicht am Hauptnetz."],
	[&"zu_steil", &"fehler", "Steigung %s %% über der Grenze von %s %% der Straßenklasse."],
	[&"kurve_eng", &"hinweis", "Kurve zu eng: Radius %d m, nötig sind %d m."],
	[&"haus_ohne_strasse", &"hinweis", "Gebäude ohne Straßenanschluss (keine Straße in %d m)."],
	[&"haus_im_wasser", &"fehler", "Gebäude steht im Wasser."],
	[&"strasse_im_wasser", &"fehler", "Straße liegt im Wasser ohne Brücke."],
	[&"kein_start", &"fehler", "Spielerstart fehlt oder liegt nicht an einer Straße."],
	[&"start_im_wasser", &"fehler", "Spielerstart liegt im Wasser."],
	[&"start_im_haus", &"fehler", "Spielerstart liegt in einem Gebäude."],
	[&"halt_ohne_strasse", &"fehler", "Haltepunkt ohne Straße (keine in %d m)."],
	[&"tunnel_ohne_ausgang", &"fehler", "Tunnel ohne Ausgang."],
	[&"portal_unter_wasser", &"fehler", "Tunnelportal liegt unter Wasser."],
	[&"start_in_sperrzone", &"fehler", "Spielerstart liegt in einer Sperrzone."],
	[&"zone_ohne_strasse", &"hinweis", "Zone ohne Straßenanschluss (keine Straße in %d m)."],
	[&"zonen_ueberlappen", &"hinweis", "Zonen %d und %d überlappen sich."],
]
## A grade up to this factor over the limit is only a hint.
const STEEP_FACTOR := 1.5
## Floats per finding from the native check.
const STRIDE := 5

const SEVERITY_NAMES := {&"fehler": "Fehler", &"hinweis": "Hinweis"}


## Findings {id, severity, text, where} from the flat native result.
static func findings(raw: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(0, raw.size() - STRIDE + 1, STRIDE):
		var kind := int(raw[i])
		if kind < 0 or kind >= KINDS.size():
			continue
		var a := raw[i + 3]
		var b := raw[i + 4]
		(
			out
			. append(
				{
					"id": KINDS[kind][0],
					"severity": severity_for(kind, a, b),
					"text": text_for(kind, a, b),
					"where": Vector2(raw[i + 1], raw[i + 2]),
				}
			)
		)
	return out


static func severity_for(kind: int, a: float, b: float) -> StringName:
	if kind == 2 and a <= b * STEEP_FACTOR:
		return &"hinweis"
	return KINDS[kind][1]


static func text_for(kind: int, a: float, b: float) -> String:
	var t: String = KINDS[kind][2]
	match kind:
		1:
			return t % int(a)
		2:
			return t % [_pct(a), _pct(b)]
		3:
			return t % [roundi(a), roundi(b)]
		4, 10, 14:
			return t % roundi(b)
		15:
			return t % [int(a) + 1, int(b) + 1]
	return t


## Percent with a German decimal comma (one place).
static func _pct(share: float) -> String:
	return ("%.1f" % (share * 100.0)).replace(".", ",")


## Place of a finding as short text ("x 120 · z −40"); empty without a place.
static func place(where: Vector2) -> String:
	if not (is_finite(where.x) and is_finite(where.y)):
		return ""
	return "x %d · z %d" % [roundi(where.x), roundi(where.y)]


## German word of the severity.
static func severity_name(sev: StringName) -> String:
	return str(SEVERITY_NAMES.get(sev, "Hinweis"))
