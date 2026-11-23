class_name BuildHistory
extends RefCounted
## Verlauf des Bau-Modus (Rückgängig/Wiederholen) auf Kartendaten-Ebene.
## Ein Eintrag hält den Zustand davor und danach (siehe [MapState]); der Aufrufer
## wendet den zurückgelieferten Zustand an. Rein, ohne Nodes.

## Der Verlauf hat sich geändert (neuer Eintrag, Rückgängig, Wiederholen).
signal changed

## Höchste Zahl gemerkter Schritte.
const MAX_ENTRIES := 200

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []


## Merkt einen Schritt; Wiederholen-Schritte verfallen.
func record(label: String, before: Dictionary, after: Dictionary) -> void:
	_undo.append({"label": label, "before": before, "after": after})
	if _undo.size() > MAX_ENTRIES:
		_undo.pop_front()
	_redo.clear()
	changed.emit()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Beschriftung des nächsten Rückgängig-Schritts, sonst "".
func undo_label() -> String:
	return "" if _undo.is_empty() else str(_undo[-1]["label"])


## Nimmt den letzten Schritt zurück; liefert den Zustand davor, leer ohne Schritt.
func undo() -> Dictionary:
	if _undo.is_empty():
		return {}
	var e: Dictionary = _undo.pop_back()
	_redo.append(e)
	changed.emit()
	return e["before"]


## Stellt den zuletzt zurückgenommenen Schritt wieder her; liefert den Zustand danach.
func redo() -> Dictionary:
	if _redo.is_empty():
		return {}
	var e: Dictionary = _redo.pop_back()
	_undo.append(e)
	changed.emit()
	return e["after"]


## Leert den Verlauf (z. B. nach dem Laden einer anderen Karte).
func clear() -> void:
	_undo.clear()
	_redo.clear()
	changed.emit()
