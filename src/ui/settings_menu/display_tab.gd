class_name DisplayTab
extends VBoxContainer
## Reiter „Anzeige“ (Platzhalter, die Zeilen folgen im nächsten Schritt).
##
## Der Platzhalter stellt nur die Schnittstelle bereit, die das Menü braucht.


## Name der Sektion, die dieser Reiter betreut.
func section_name() -> StringName:
	return &"display"


## Zeilen mit den Werten der Sektion befüllen (hier noch leer).
func refresh() -> void:
	pass


## Erstes Steuerelement des Reiters (hier noch keins).
func first_focus() -> Control:
	return null


## Ist ein Bestätigungsdialog offen? (hier nein)
func is_dialog_open() -> bool:
	return false


## Den Bestätigungsdialog abbrechen (hier keiner vorhanden).
func cancel_dialog() -> void:
	pass
