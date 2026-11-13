extends "res://tests/test_case.gd"
## Tests für AudioShutdown (Klang-Spieler räumen vor dem Beenden).


## Baum mit zwei Spielern und einem Zwischenkoten ohne Spieler.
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


## Beide Spieler werden beim Stoppen gezählt und sind danach nicht mehr aktiv;
## der Zwischenkote ohne Spieler zählt nicht mit.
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


## Ein Baum ohne Spieler meldet 0, ohne etwas zu tun.
func test_stop_all_on_empty_tree() -> void:
	var holder := Node.new()
	holder.add_child(Node.new())
	assert_true(AudioShutdown.stop_all(holder) == 0, "null Spieler")
	holder.free()
