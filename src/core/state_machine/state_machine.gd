class_name StateMachine
extends RefCounted
## Kleine, knotenlose Zustandsmaschine für Verhalten mit mehreren Zuständen.
##
## Zustände sind [State]-Objekte und melden über ihr Signal den Folgezustand;
## die Maschine ruft [method update] pro Frame auf dem aktuellen Zustand.

## Signal beim Wechsel: vom alten auf den neuen Zustand.
signal state_changed(from: StringName, to: StringName)

## Zustände nach Namen.
var _states: Dictionary = {}

## Der aktuelle Zustand (null, bevor die Maschine startet).
var current: State

## Name des aktuellen Zustands.
var current_name: StringName = &""


## Registriert einen Zustand und verbindet dessen finished-Signal.
func add(state_name: StringName, state: State) -> void:
	_states[state_name] = state
	state.machine = self
	state.finished.connect(transition_to)


## Startet die Maschine im benannten Zustand.
func start(state_name: StringName) -> void:
	current_name = state_name
	current = _states[state_name]
	current.enter()


## Verwechselt den aktuellen gegen den benannten Zustand.
func transition_to(state_name: StringName) -> void:
	if not _states.has(state_name):
		push_error("Zustand fehlt: %s" % state_name)
		return
	var from: StringName = current_name
	if current != null:
		current.exit()
	current_name = state_name
	current = _states[state_name]
	current.enter()
	state_changed.emit(from, state_name)


## Übergibt die Framezeit an den aktuellen Zustand.
func update(delta: float) -> void:
	if current != null:
		current.update(delta)


## True, wenn der Zustand registriert ist.
func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


## Löst alle Verbindungen, damit die Maschine keine Zustände und die Zustände
## die Maschine nicht mehr halten (Referenzzyklus für den Abbau).
func detach() -> void:
	for state: State in _states.values():
		state.finished.disconnect(transition_to)
		state.machine = null
	_states.clear()
	current = null
	current_name = &""
