extends "res://tests/test_case.gd"
## The key shown on the prompt for getting in is the one that is really bound to it.


func test_default_prompt_shows_the_bound_key() -> void:
	var prompt := ActionPrompt.new()
	var shown := ""
	for event: InputEvent in InputMap.action_get_events(prompt.action):
		var key := event as InputEventKey
		if key != null:
			shown = OS.get_keycode_string(key.physical_keycode)
	assert_eq(prompt.keys, shown)
	prompt.free()
