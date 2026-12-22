extends "res://tests/test_case.gd"
## Esc / pad B leave the open mode in the home (pet screen, lift panel, look editor, seat)
## instead of opening the pause menu over it: the game session sits last in the world and gets
## Esc first, so it asks [EscapeChain] before it pauses. Every mode answers the chain.


func test_open_pet_screen_takes_esc_once() -> void:
	var panel := PetPanel.new()
	panel.open()
	assert_true(EscapeChain.first([panel]), "open pet screen takes Esc")
	assert_true(not panel.visible, "and is closed")
	assert_true(not EscapeChain.first([panel]), "closed: Esc goes on to the pause menu")
	panel.free()


func test_lift_panel_takes_esc_only_while_open() -> void:
	var lift := InteriorLiftPanel.new()
	assert_true(lift.is_in_group(EscapeChain.GROUP), "lift panel is in the chain")
	assert_true(not EscapeChain.first([lift]), "shut panel lets Esc through")
	lift.free()


func test_newest_mode_first_and_hooks() -> void:
	var calls: Array[String] = []
	var owner := Node.new()
	EscapeChain.hook(owner, _note.bind(calls, "alt"))
	var newer := Node.new()
	EscapeChain.hook(newer, _note.bind(calls, "neu"))
	var hooks: Array = [owner.get_child(0), newer.get_child(0)]
	assert_true(EscapeChain.first(hooks), "a mode took it")
	assert_eq(calls, ["neu"] as Array[String], "the newest one, only")
	assert_true(owner.get_child(0).is_in_group(EscapeChain.GROUP), "hook joins the chain")
	owner.free()
	newer.free()


func test_home_modes_answer_the_chain() -> void:
	var use := HomeUse.new()
	assert_true(use.is_in_group(EscapeChain.GROUP), "seat use is in the chain")
	assert_true(not use.escape_close(), "standing: nothing to leave")
	use.free()
	var look := MirrorLook.new()
	assert_true(look.is_in_group(EscapeChain.GROUP), "look editor is in the chain")
	look.free()


func _note(calls: Array[String], what: String) -> bool:
	calls.append(what)
	return true
