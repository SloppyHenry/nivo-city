class_name MapLiveDesk
extends RefCounted
## Answers the requests of the live connection ([MapLive]) on the open map: `info`, `get`,
## `apply`, `undo`, `redo`, `save`. A change arrives as the changed keys of `karte.json`, is
## checked like a file from disk and becomes one step of the editor's history. The revision
## tells whether the player changed the map meanwhile. [MapLiveLog] keeps what happened and
## holds changes back while the player has paused or stopped the AI.

## A change went through: [param diff] of [method MapLiveDiff.compare] and the place the
## tool named (Vector2.INF = none).
signal applied(diff: Dictionary, at: Vector2)

const LABEL := "KI-Änderung"
## Key of `karte.json` → fields of [MapState] it holds.
const FIELDS := {
	"knoten": ["nodes"],
	"segmente": ["segments"],
	"plaetze": ["plazas"],
	"gebaeude": ["buildings_placed", "buildings_removed"],
	"gruen": ["greenery_areas", "greenery_objects"],
	"props": ["props"],
	"haltepunkte": ["stops"],
	"viertel": ["districts"],
	"spieler_start": ["player_start"],
	"zonen": ["zones"],
	"orte": ["places"],
	"starts": ["starts"],
	"gelaende": ["terrain"],
	"umgebung": ["environment"],
	"rand": ["edge"],
	"ubahn": ["metro"],
}
## Follow from the content; ignored in a change.
const DERIVED: Array[String] = ["version", "braucht"]

var map: MapData
var log := MapLiveLog.new()
## Why no change is possible right now ("" = possible): `busy` or `playing`.
var blocked := func() -> String: return ""
## Shows [param state] in the editor with a history step ([param label], [param state]).
var replace := func(_label: String, _state: Dictionary) -> void: pass
## One step back (false) or forward (true); true if there was one.
var step := func(_forward: bool) -> bool: return false
## Saves the map; error text or "".
var save := func() -> String: return ""
var map_id := func() -> String: return ""


func setup(m: BuildMode) -> void:
	map = m.map
	blocked = func() -> String: return _blocked(m)
	map_id = func() -> String: return m.maps.session.map_id
	replace = m.replace_state
	step = func(forward: bool) -> bool:
		if not (m.history.can_redo() if forward else m.history.can_undo()):
			return false
		if forward:
			m.redo()
		else:
			m.undo()
		return true
	save = func() -> String:
		if m.maps.session.map_id.is_empty():
			return "unnamed"
		m.roads.save()
		return "not saved" if m.maps.session.dirty else ""


static func _blocked(m: BuildMode) -> String:
	if m.mode != BuildSwitch.Mode.BAUEN:
		return "playing"
	var pulling := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if pulling or m.houses.actions.is_busy() or m.terrain.is_busy():
		return "busy"
	return ""


func handle(rq: Dictionary) -> Dictionary:
	var op := str(rq.get("op", ""))
	log.heard(rq, Time.get_ticks_msec())
	if op == "hello":
		return {"ok": true}
	if op == "info":
		return _ok()
	if op == "get":
		var out := _ok()
		out["doc"] = MapCodec.to_dict(map)
		return out
	var why := log.gate()
	if why.is_empty():
		why = blocked.call()
	return _change(op, rq) if why.is_empty() else _error(why)


func _change(op: String, rq: Dictionary) -> Dictionary:
	match op:
		"apply":
			return _apply(rq)
		"undo", "redo":
			return _step(op == "redo", rq)
		"save":
			var why: String = save.call()
			return _ok() if why.is_empty() else _error(why)
	return _error("unknown request")


func _step(forward: bool, rq: Dictionary) -> Dictionary:
	var was := MapState.capture(map)
	if not step.call(forward):
		return _error("nothing to %s" % ("redo" if forward else "undo"))
	_note(rq, was)
	return _ok()


## Writes the change from state [param was] to now into the log and reports it.
func _note(rq: Dictionary, was: Dictionary) -> void:
	var now := MapState.capture(map)
	var diff := MapLiveDiff.compare(was, now)
	log.took(str(rq.get("tool", "")), str(diff["text"]), was, was.hash(), now.hash())
	applied.emit(diff, _place(rq.get("at")))


## Point [param v] of a request, kept on the map; Vector2.INF without one.
func _place(v: Variant) -> Vector2:
	if not v is Array or (v as Array).size() != 2:
		return Vector2.INF
	for n: Variant in v:
		if not (n is float or n is int) or not is_finite(float(n)):
			return Vector2.INF
	return Vector2(float(v[0]), float(v[1])).clamp(map.bounds.position, map.bounds.end)


## The map as it was before the first change of the AI, as one more step of the history;
## the AI is stopped, or it would go on at once. Text for the status line.
func take_back() -> String:
	if log.steps == 0:
		return "Die KI hat noch nichts gebaut."
	var why: String = blocked.call()
	if not why.is_empty():
		return "Gerade nicht möglich, der Editor arbeitet noch."
	var n := log.steps
	log.stop()
	replace.call("KI-Änderungen zurückgenommen", log.before)
	log.reset()
	return "%d KI-Schritte zurückgenommen, KI gestoppt · Strg+Z holt alles wieder" % n


## Fingerprint of the map content.
func revision() -> int:
	return MapState.capture(map).hash()


func _ok() -> Dictionary:
	return {"ok": true, "revision": revision(), "name": map.map_name, "id": map_id.call()}


static func _error(text: String) -> Dictionary:
	return {"ok": false, "error": text}


## Takes over the keys in `rq["changes"]` (null = key removed).
func _apply(rq: Dictionary) -> Dictionary:
	if int(rq.get("revision", -1)) != revision():
		return _error("changed")
	if not rq.get("changes") is Dictionary:
		return _error("changes missing")
	var changes: Dictionary = rq["changes"]
	# Through text like a saved file, so the check sees what would be on disk.
	var doc: Dictionary = JSON.parse_string(JSON.stringify(MapCodec.to_dict(map), "", false))
	var fields: Array[String] = []
	for key: String in changes:
		if DERIVED.has(key):
			continue
		if not FIELDS.has(key):
			return _error("%s cannot be changed in the editor" % key)
		fields.append_array(Array(FIELDS[key], TYPE_STRING, &"", null))
		if changes[key] == null:
			doc.erase(key)
		else:
			doc[key] = changes[key]
	doc["version"] = float(MapFeatures.version_for(doc))
	doc["braucht"] = MapFeatures.used(doc)
	var errors := MapValidator.validate(doc)
	if not errors.is_empty():
		return _error("; ".join(errors.slice(0, 5)))
	var parsed := MapState.capture(MapCodec.from_dict(doc))
	var state := MapState.capture(map)
	for f: String in fields:
		state[f] = parsed[f]
	var was := MapState.capture(map)
	replace.call(LABEL, state)
	_note(rq, was)
	return _ok()
