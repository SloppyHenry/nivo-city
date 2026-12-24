extends "res://tests/test_case.gd"
## Posters in the subway stations ([MetroPosters]).


func test_every_motif_hangs_somewhere_and_none_twice_in_a_station() -> void:
	var seen := {}
	for station: int in 5:
		var here := MetroPosters.motifs(station)
		assert_eq(here.size(), MetroPosters.PLACES.size())
		for i: int in here.size():
			assert_eq(here[i][0], MetroPosters.PLACES[i][2], "right shape for the place")
			assert_eq(here.count(here[i]), 1, "%s twice in station %d" % [here[i], station])
			seen[str(here[i])] = true
			assert_true(ResourceLoader.exists(MetroPosters.path_of(here[i][0], here[i][1])))
	assert_eq(seen.size(), MetroPosters.TALLS + MetroPosters.WIDES)


## Measured walls of a station of four modules: lift doors, stairs and name boards stay free.
func test_nothing_is_covered() -> void:
	var taken: Array[Vector2] = [
		Vector2(-29.75, -26.0),
		Vector2(-21.75, -16.75),
		Vector2(-9.75, -6.0),
		Vector2(6.0, 10.0),
		Vector2(16.75, 22.0),
		Vector2(26.25, 30.0)
	]
	for place: Array in MetroPosters.PLACES:
		var size := MetroPosters.WIDE if place[2] else MetroPosters.TALL
		var half := size.x * 0.5 + MetroPosters.FRAME
		for t: Vector2 in taken:
			var free: bool = place[1] + half <= t.x or place[1] - half >= t.y
			assert_true(free, "poster at %.1f, taken %s" % [place[1], t])
	var posters := MetroPosters.create(0)
	assert_eq(posters.get_child_count(), MetroPosters.PLACES.size())
	posters.free()
