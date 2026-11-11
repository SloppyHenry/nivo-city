class_name GraphicsTab
extends VBoxContainer
## Reiter „Grafik“ (Platzhalter, die Zeilen folgen im nächsten Schritt).
##
## Der Platzhalter stellt nur die Schnittstelle bereit, die das Menü braucht.


## Name der Sektion, die dieser Reiter betreut.
func section_name() -> StringName:
	return &"graphics"


## Zeilen mit den Werten der Sektion befüllen (hier noch leer).
func refresh() -> void:
	pass


## Erstes Steuerelement des Reiters (hier noch keins).
func first_focus() -> Control:
	return null
