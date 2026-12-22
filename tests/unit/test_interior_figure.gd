extends "res://tests/test_case.gd"
## The figure on foot is freed when the player gets into a car: the interiors must let go of it.


## Interiors whose figure was freed since the last physics step.
func _after_getting_in() -> InteriorGame:
	var game := InteriorGame.new()
	var figure := AvatarController.new()
	game._avatar = figure
	figure.free()
	return game


func test_no_freed_figure_is_handed_out() -> void:
	var game := _after_getting_in()
	var handed: Variant = game.avatar()
	assert_true(typeof(handed) == TYPE_NIL, "null instead of a freed figure")
	_done(game)


func test_the_next_step_lets_go_of_the_figure() -> void:
	var game := _after_getting_in()
	game._physics_process(0.02)
	assert_true(typeof(game._avatar) == TYPE_NIL, "reference dropped")
	assert_true(game.place.is_empty())
	_done(game)


## Everything the interiors own is only added to the tree in [method InteriorGame.setup].
func _done(game: InteriorGame) -> void:
	for node: Node in [
		game.streamer, game.home, game.editor, game.flats, game._hint, game._panel_lock
	]:
		node.free()
	game.free()
