extends "res://tests/test_case.gd"
## Posters in the subway stations ([MetroPosters]).

const WALLS: Array[String] = ["beton", "fliesen", "glas"]
## What is on the wall of a module, along it from its middle (m): an end module has the name
## board and the doors of the lift, one in between only the name board.
const END: Array[Vector2] = [Vector2(-5.75, -2.0), Vector2(2.25, 7.25)]
const MIDDLE: Array[Vector2] = [Vector2(-1.9, 2.0)]


func test_every_motif_hangs_somewhere_and_none_twice_in_a_station() -> void:
	var seen := {}
	for station: int in 6:
		var at := MetroPosters.places(4, WALLS[station % WALLS.size()])
		var here := MetroPosters.motifs(station, at)
		assert_eq(here.size(), at.size())
		for i: int in here.size():
			assert_eq(here[i][0], at[i][2], "right shape for the place")
			assert_eq(here.count(here[i]), 1, "%s twice in station %d" % [here[i], station])
			seen[str(here[i])] = true
			assert_true(ResourceLoader.exists(MetroPosters.path_of(here[i][0], here[i][1])))
	assert_eq(seen.size(), MetroPosters.TALLS + MetroPosters.WIDES)


## Lift doors, stairs and name boards stay free, and posters do not overlap.
func test_nothing_is_covered() -> void:
	for modules: int in range(2, 7):
		var taken := _taken(modules)
		for wall: String in WALLS:
			var at := MetroPosters.places(modules, wall)
			for i: int in at.size():
				var way := _span(at[i])
				var where := "%s, %d modules, poster at %.1f" % [wall, modules, at[i][1]]
				assert_true(absf(at[i][1]) + 1.5 < modules * 8.0, where)
				for t: Vector2 in taken:
					assert_true(way.y <= t.x or way.x >= t.y, "%s on %s" % [where, t])
				for k: int in i:
					var other := _span(at[k])
					var apart := way.y <= other.x or way.x >= other.y
					assert_true(apart or at[i][0] != at[k][0], where + " on another one")
	var posters := MetroPosters.create(0, "beton", 3)
	assert_eq(posters.get_child_count(), MetroPosters.places(3, "beton").size())
	posters.free()


func _span(place: Array) -> Vector2:
	var size := MetroPosters.WIDE if place[2] else MetroPosters.TALL
	var half := size.x * 0.5 + MetroPosters.FRAME
	return Vector2(place[1] - half, place[1] + half)


func _taken(modules: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in modules:
		var middle := (i + 0.5) * MetroKit.MODULE - modules * 8.0
		var last := i == modules - 1
		for t: Vector2 in END if i == 0 or last else MIDDLE:
			var span := Vector2(-t.y, -t.x) if last else t
			out.append(span + Vector2.ONE * middle)
	return out
