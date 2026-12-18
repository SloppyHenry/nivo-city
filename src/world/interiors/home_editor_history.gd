class_name HomeEditorHistory
extends RefCounted
## Undo and redo of one editor session. Every step is a list of server actions and their
## counter actions (undo is just another action for the server, so every player sees it).
## The server answers in order: [method confirm] takes the next answered actions and learns
## the ids of new pieces (the counter action of a purchase is "zuruecknehmen" of exactly that
## id), [method fail] drops a refused one. Undo and redo wait until all answers are in.

signal changed

## Actions that create a new id: prefix of the id.
const NEW_ID := {"setzen": "m", "wand_bauen": "w", "wand_abreissen": "a"}
const LIMIT := 60

var _done: Array[Dictionary] = []
var _undone: Array[Dictionary] = []
## Sent and not yet answered: {entry (or null), phase "do" | "undo" | "redo", i}.
var _pending: Array[Dictionary] = []


func can_undo() -> bool:
	return _pending.is_empty() and not _done.is_empty()


func can_redo() -> bool:
	return _pending.is_empty() and not _undone.is_empty()


func waiting() -> int:
	return _pending.size()


## A new step of the user; returns the actions to send. Without [param undos] the step
## is sent but cannot be undone.
func record(dos: Array, undos: Array) -> Array:
	var e: Variant = null
	if undos.size() == dos.size() and not dos.is_empty():
		e = {"do": dos.duplicate(true), "undo": undos.duplicate(true), "made": {}}
		_done.append(e)
		_undone.clear()
		if _done.size() > LIMIT:
			_done.pop_front()
	for i: int in dos.size():
		_pending.append({"entry": e, "phase": "do", "i": i})
	changed.emit()
	return dos


func undo() -> Array:
	if not can_undo():
		return []
	var e: Dictionary = _done.pop_back()
	_undone.append(e)
	for i: int in (e["undo"] as Array).size():
		_pending.append({"entry": e, "phase": "undo", "i": i})
	changed.emit()
	return (e["undo"] as Array).duplicate(true)


func redo() -> Array:
	if not can_redo():
		return []
	var e: Dictionary = _undone.pop_back()
	_done.append(e)
	for i: int in (e["do"] as Array).size():
		_pending.append({"entry": e, "phase": "redo", "i": i})
	changed.emit()
	return (e["do"] as Array).duplicate(true)


## The server took the next [param n] actions; [param next_id] is `naechste_id` afterwards.
func confirm(n: int, next_id: int) -> void:
	n = mini(n, _pending.size())
	if n <= 0:
		return
	var batch := _pending.slice(0, n)
	_pending.assign(_pending.slice(n))
	var made := 0
	for item: Dictionary in batch:
		if NEW_ID.has(str(_action_of(item).get("art", ""))):
			made += 1
	var id := next_id - made
	for item: Dictionary in batch:
		var art := str(_action_of(item).get("art", ""))
		if NEW_ID.has(art) and item["phase"] != "undo":
			_made(item, "%s%d" % [NEW_ID[art], id])
		if NEW_ID.has(art):
			id += 1
	changed.emit()


## The server refused the next action: that step leaves the history.
func fail() -> void:
	if _pending.is_empty():
		return
	var e: Variant = _pending.pop_front()["entry"]
	if e != null:
		_drop(_done, e)
		_drop(_undone, e)
		_pending.assign(
			_pending.filter(func(p: Dictionary) -> bool: return not is_same(p["entry"], e))
		)
	changed.emit()


static func _drop(list: Array[Dictionary], e: Variant) -> void:
	for i: int in range(list.size() - 1, -1, -1):
		if is_same(list[i], e):
			list.remove_at(i)


func clear() -> void:
	_done.clear()
	_undone.clear()
	_pending.clear()
	changed.emit()


func _action_of(item: Dictionary) -> Dictionary:
	var e: Variant = item["entry"]
	if e == null:
		return {}
	var list: Array = (e as Dictionary)["undo" if item["phase"] == "undo" else "do"]
	return list[int(item["i"])] as Dictionary


## Action [param item] created id [param uid]: its counter action takes exactly that id;
## a redo that got a new id renames the old one everywhere in the history.
func _made(item: Dictionary, uid: String) -> void:
	var e := item["entry"] as Dictionary
	var i := int(item["i"])
	var old := str((e["made"] as Dictionary).get(i, ""))
	if not old.is_empty() and old != uid:
		_rename(old, uid)
	(e["made"] as Dictionary)[i] = uid
	var undos: Array = e["undo"]
	var u := undos[undos.size() - 1 - i] as Dictionary
	if str(u.get("art", "")) == "zuruecknehmen":
		u["ziel"] = uid


func _rename(old: String, uid: String) -> void:
	for e: Dictionary in _done + _undone:
		for list: Array in [e["do"], e["undo"]]:
			for a: Dictionary in list:
				for k: String in ["uid", "ziel", "auf"]:
					if str(a.get(k, "")) == old:
						a[k] = uid
