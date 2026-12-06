extends "res://tests/test_case.gd"
## Tests for AudioShutdown (clean up sound players before quitting).


## Tree with two players and an intermediate node without a player.
func _tree() -> Node:
	var holder := Node.new()
	var inner := Node.new()
	holder.add_child(inner)
	var click := AudioStreamPlayer.new()
	click.stream = load(SoundPaths.UI_CLICK) as AudioStreamWAV
	inner.add_child(click)
	var hover := AudioStreamPlayer.new()
	hover.stream = load(SoundPaths.UI_HOVER) as AudioStreamWAV
	inner.add_child(hover)
	inner.add_child(Node.new())
	return holder


## Both players are counted when stopping and are no longer active afterward;
## the intermediate node without a player doesn't count.
func test_stop_all_stops_both_players() -> void:
	var holder := _tree()
	var inner: Node = holder.get_children()[0]
	var click: AudioStreamPlayer = inner.get_children()[0] as AudioStreamPlayer
	var hover: AudioStreamPlayer = inner.get_children()[1] as AudioStreamPlayer
	click.play()
	hover.play()
	var count: int = AudioShutdown.stop_all(holder)
	assert_true(count == 2, "nur die beiden Spieler gezählt")
	assert_true(not click.is_playing(), "Klick-Spieler gestoppt")
	assert_true(not hover.is_playing(), "Hover-Spieler gestoppt")
	holder.free()


## A tree without players reports 0 without doing anything.
func test_stop_all_on_empty_tree() -> void:
	var holder := Node.new()
	holder.add_child(Node.new())
	assert_true(AudioShutdown.stop_all(holder) == 0, "null Spieler")
	holder.free()
