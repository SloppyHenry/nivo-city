class_name State
extends RefCounted
## Ein Zustand einer [StateMachine].
##
## Der Zustand meldet über [signal finished] den Folgezustand; die Maschine ruft
## [method enter], [method exit] und [method update] an. Zustände halten keine
## Node-Referenzen auf die Maschine außer [member machine].

## Signal auf den Folgezustand: die Maschine wechselt dahin.
signal finished(next_state: StringName)

## Die Maschine, zu der dieser Zustand gehört.
var machine: StateMachine


## Wird beim Betreten des Zustands aufgerufen.
func enter() -> void:
	pass


## Wird beim Verlassen des Zustands aufgerufen.
func exit() -> void:
	pass


## Pro Frame; der Zustand entscheidet über seinen Wechsel.
func update(_delta: float) -> void:
	pass
