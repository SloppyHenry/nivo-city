class_name OfferLamp
extends RefCounted
## State of the lamp that asks the player to look into the orders menu: lit while there is an
## offer the player has not seen yet. Opening the menu switches it off, a new offer switches it
## on again, also when it replaces an old one. Dark during a mission (nothing can be accepted).

var _open: Array[String] = []
var _seen: Array[String] = []
var _busy := false


## [param ids] are the open offers now; [param busy]: a mission is running.
func show_offers(ids: Array[String], busy: bool) -> void:
	_open = ids
	_busy = busy
	_seen = _seen.filter(func(id: String) -> bool: return id in ids)


## The orders menu is open: everything on offer counts as seen.
func acknowledge() -> void:
	_seen = _open.duplicate()


func is_lit() -> bool:
	return not _busy and _open.any(func(id: String) -> bool: return not id in _seen)
