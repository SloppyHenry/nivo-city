class_name MetroText
extends RefCounted
## Words of the subway tool: figures at the pointer, depths and numbers.

## What the pointer snapped to, by the kind in `MetroNative.refresh`.
const SNAPS: Array[String] = ["", "Bahnhof", "Anschluss", "gerade weiter", "Straßenmitte", ""]
## Above this radius a curve looks straight (m).
const STRAIGHT := 2000.0
const FLAT := 0.0005


## Label at the pointer; [param trouble] comes from `MetroNative.trouble`.
static func figures(state: Dictionary, trouble: Dictionary) -> String:
	var out: Array[String] = []
	if not trouble.is_empty():
		out.append(str(trouble["text"]))
		out.append("Grüner Kreis: hier passt er" if trouble.has("spot") else str(trouble["advice"]))
	elif bool(state["blocked"]):
		out.append("Hier passt kein Bahnhof")
	elif bool(state["clash"]):
		out.append("Kreuzt eine andere Strecke: tiefer legen")
	elif bool(state["led"]):
		out.append("Nächste mögliche Lage")
	var snap := SNAPS[clampi(int(state["kind"]), 0, SNAPS.size() - 1)]
	if not snap.is_empty():
		out.append(snap)
	if int(state["track"]) > 0:
		out.append(track(state))
	return "\n".join(out.filter(func(t: String) -> bool: return not t.is_empty()))


static func track(state: Dictionary) -> String:
	var parts: Array[String] = ["%d m" % roundi(float(state["length"]))]
	if float(state["radius"]) < STRAIGHT:
		parts.append("Radius %d m" % roundi(float(state["radius"])))
	if float(state["grade"]) > FLAT:
		parts.append("Steigung %s %%" % number(float(state["grade"]) * 100.0))
	return " · ".join(parts)


static func is_bad(state: Dictionary, trouble: Dictionary) -> bool:
	return bool(state["blocked"]) or bool(state["clash"]) or bool(trouble.get("error", false))


## Rail top [param y] below a surface at [param ground].
static func depth(y: float, ground: float) -> String:
	return "%s m tief" % number(ground - y)


static func number(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


## "alle 2 min", "alle 1:30 min".
static func headway(seconds: float) -> String:
	var s := roundi(seconds)
	return "%d min" % (s / 60) if s % 60 == 0 else "%d:%02d min" % [s / 60, s % 60]


## Name of the kind of trains [param kind] of the map.
static func train(kind: String) -> String:
	var names := {"nachtlinie": "Nachtlinie", "modern": "Modern"}
	return names.get(MetroStock.kind_of(kind), "Standard")


static func findings(list: Array[Dictionary]) -> String:
	var errors := list.filter(func(f: Dictionary) -> bool: return bool(f["error"])).size()
	if list.is_empty():
		return "Alles in Ordnung"
	if errors == 0:
		return "1 Hinweis" if list.size() == 1 else "%d Hinweise" % list.size()
	return "1 Problem" if errors == 1 else "%d Probleme" % errors
