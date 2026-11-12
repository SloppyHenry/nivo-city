extends "res://tests/test_case.gd"
## Tests für State und StateMachine.


## Zählzustand: zählt enter(), exit() und update() mit.
class CountingState:
	extends State
	var entered: int = 0
	var exited: int = 0
	var ticks: float = 0.0

	func enter() -> void:
		entered += 1

	func exit() -> void:
		exited += 1

	func update(delta: float) -> void:
		ticks += delta


## Maschine mit den Zuständen a und b, beide frisch gezählt.
func _machine() -> StateMachine:
	var machine := StateMachine.new()
	machine.add(&"a", CountingState.new())
	machine.add(&"b", CountingState.new())
	return machine


## Löst die Maschine am Ende eines Tests, damit der Zyklus den Test verlässt.
func _finish(machine: StateMachine) -> void:
	machine.detach()


## start ruft enter() des Anfangszustands auf.
func test_start_enters_state() -> void:
	var machine := _machine()
	machine.start(&"a")
	assert_eq(machine.current_name, &"a", "Name des Anfangszustands.")
	var state := machine.current as CountingState
	assert_eq(state.entered, 1, "enter() wurde nicht aufgerufen.")
	_finish(machine)


## exit() des alten und enter() des neuen Zustands, dazu das Wechsel-Signal.
func test_transition_exits_and_enters() -> void:
	var a := CountingState.new()
	var b := CountingState.new()
	var machine := StateMachine.new()
	machine.add(&"a", a)
	machine.add(&"b", b)
	var log: Array[StringName] = []
	machine.state_changed.connect(
		func(from: StringName, to: StringName) -> void:
			log.append(from)
			log.append(to)
	)
	machine.start(&"a")
	machine.transition_to(&"b")
	assert_eq(a.exited, 1, "alter Zustand wird verlassen.")
	assert_eq(b.entered, 1, "neuer Zustand wird betreten.")
	assert_eq(machine.current_name, &"b", "Name nach dem Wechsel.")
	assert_true(machine.current == b, "current zeigt auf b.")
	assert_eq(log.size(), 2, "Signal mit zwei Namen.")
	assert_eq(log[0], &"a", "from im Signal.")
	assert_eq(log[1], &"b", "to im Signal.")
	_finish(machine)


## Das finished-Signal eines Zustands wechselt in den gemeldeten Zustand.
func test_finished_signal_transitions() -> void:
	var a := CountingState.new()
	var b := CountingState.new()
	var machine := StateMachine.new()
	machine.add(&"a", a)
	machine.add(&"b", b)
	machine.start(&"a")
	a.finished.emit(&"b")
	assert_eq(machine.current_name, &"b", "finished wechselt nach b.")
	assert_eq(a.exited, 1, "a wird über finished verlassen.")
	assert_true(b.entered > 0, "b wird über finished betreten.")
	_finish(machine)


## update() reicht die Framezeit an den aktuellen Zustand weiter.
func test_update_forwards_delta() -> void:
	var machine := _machine()
	machine.start(&"a")
	machine.update(0.25)
	machine.update(0.25)
	var state := machine.current as CountingState
	assert_almost_eq(state.ticks, 0.5, 0.0001, "Framezeit summiert sich.")
	_finish(machine)


## Ein unbekannter Zustand wird gemeldet, aber nicht gewechselt.
func test_unknown_state_is_ignored() -> void:
	var machine := _machine()
	machine.start(&"a")
	machine.transition_to(&"fehlend")
	assert_true(machine.has_state(&"a"), "a bleibt registriert.")
	assert_false(machine.has_state(&"fehlend"), "fehlend ist nicht bekannt.")
	assert_eq(machine.current_name, &"a", "Name bleibt nach dem Fehlversuch.")
	assert_true(machine.current != null, "current bleibt gesetzt.")
	_finish(machine)


## detach löst den Zyklus: Zustände halten die Maschine danach nicht mehr.
func test_detach_releases_states() -> void:
	var machine := _machine()
	machine.start(&"a")
	var a := machine.current as CountingState
	assert_true(a.machine == machine, "Zustand hält die Maschine.")
	machine.detach()
	assert_true(a.machine == null, "Zustand ohne Maschine nach detach.")
	assert_true(machine.current == null, "current nach detach.")
	assert_false(machine.has_state(&"a"), "Keine Zustände mehr nach detach.")
	a.finished.emit(&"b")
	assert_true(machine.current == null, "finished nach detach wechselt nicht.")
