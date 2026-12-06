class_name StateMachine
extends RefCounted
## Small, node-free state machine for behavior with several states.
##
## States are [State] objects and report the next state through their signal;
## the machine calls [method update] on the current state every frame.

## Signal on a transition: from the old to the new state.
signal state_changed(from: StringName, to: StringName)

## States by name.
var _states: Dictionary = {}

## The current state (null before the machine starts).
var current: State

## Name of the current state.
var current_name: StringName = &""


## Registers a state and connects its finished signal.
func add(state_name: StringName, state: State) -> void:
	_states[state_name] = state
	state.machine = self
	state.finished.connect(transition_to)


## Starts the machine in the named state.
func start(state_name: StringName) -> void:
	current_name = state_name
	current = _states[state_name]
	current.enter()


## Swaps the current state for the named one.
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


## Passes the frame time to the current state.
func update(delta: float) -> void:
	if current != null:
		current.update(delta)


## True if the state is registered.
func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


## Breaks all connections so the machine no longer holds the states and the states
## no longer hold the machine (reference cycle on teardown).
func detach() -> void:
	for state: State in _states.values():
		state.finished.disconnect(transition_to)
		state.machine = null
	_states.clear()
	current = null
	current_name = &""
