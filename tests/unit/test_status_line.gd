extends "res://tests/test_case.gd"
## HUD line and test booking: text, display only after two frames.


func test_text() -> void:
	var state := ClientState.new()
	assert_eq(StatusLine.line(state), "")
	state.welcomed = true
	state.cash = 200
	state.clock_seconds = 30.0
	assert_eq(StatusLine.line(state), "21:30 · 200 CR")


func test_test_booking_appears_later_not_at_once() -> void:
	var frame: Array[int] = [1]
	var ends := LocalLink.pair(func() -> int: return frame[0])
	var host := GameHost.new()
	host.setup(ends[1])
	var client := GameClient.new()
	client.setup(ends[0])
	var line := StatusLine.new()
	client.state_changed.connect(line.show_state)
	client._ready()
	var step := func() -> void:
		frame[0] += 1
		host._process(0.0)
		client._process(0.0)
	step.call()
	step.call()
	assert_eq(line.text.get_slice("\n", 0), "21:00 · 200 CR")
	client.request_test_booking()
	assert_eq(line.text.get_slice("\n", 0), "21:00 · 200 CR", "nicht sofort")
	step.call()
	assert_eq(line.text.get_slice("\n", 0), "21:00 · 200 CR", "Anfrage beim Server")
	step.call()
	assert_eq(line.text.get_slice("\n", 0), "21:00 · 210 CR")
	line.free()
	host.free()
	client.free()
