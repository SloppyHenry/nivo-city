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


func _prompt(from: Node) -> ActionPrompt:
	var out := ActionPrompt.use_key(str(from.name), from.get_meta.bind(&"verb"))
	from.set_meta(&"verb", "Tun")
	return out


## Two things for F at the same spot: only the one that gets the key shows its prompt.
func test_one_prompt_per_key() -> void:
	var root := Node.new()
	var prompts: Array[ActionPrompt] = []
	for i: int in 3:
		var thing := Node.new()
		thing.name = "Ding%d" % i
		root.add_child(thing)
		prompts.append(_prompt(thing))
	prompts[2].keys = "E"
	for p: ActionPrompt in prompts:
		root.add_child(p)
		p._enter_tree()  # the test runner has no running tree
		p._ready()
	for turn: int in 2:
		for p: ActionPrompt in prompts:
			p._process(1.0)
	assert_eq(prompts.map(func(p: ActionPrompt) -> bool: return p.showing()), [false, true, true])
	root.get_node("Ding1").set_meta(&"verb", "")
	for turn: int in 2:
		for p: ActionPrompt in prompts:
			p._process(1.0)
	assert_eq(prompts.map(func(p: ActionPrompt) -> bool: return p.showing()), [true, false, true])
	for p: ActionPrompt in prompts:
		p._exit_tree()
	root.free()
