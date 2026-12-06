class_name State
extends RefCounted
## A state of a [StateMachine].
##
## The state reports the next state through [signal finished]; the machine calls
## [method enter], [method exit] and [method update]. States hold no
## node references to the machine except [member machine].

## Signal with the next state: the machine switches to it.
signal finished(next_state: StringName)

## The machine this state belongs to.
var machine: StateMachine


## Called when entering the state.
func enter() -> void:
	pass


## Called when leaving the state.
func exit() -> void:
	pass


## Per frame; the state decides on its transition.
func update(_delta: float) -> void:
	pass
