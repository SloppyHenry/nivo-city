extends "res://tests/test_case.gd"
## The fixed footprints belong to models that exist and stay close to them ([PlanRects]).

## A model may reach this far past its fixed rectangle (m).
const MAX_OVER := 0.25
## and stay this far behind it; more needs a model name of its own.
const MAX_SHORT := 2.5


func test_fixed_rects_stay_close_to_their_models() -> void:
	assert_true(PlanRects.keys().size() > 0, "Planungsmaße geladen")
	for key: String in PlanRects.keys():
		assert_true(BuildingAssets.exists(key), key)
		var fixed := PlanRects.of(key)
		assert_eq(BuildingAssets.rect(key), fixed, key)
		var box := BuildingAssets.aabb(key)
		var own := BuildingEntrances.body_rect(box, BuildingAssets.entrances(key))
		if RideModel.known(key):  # its stairs and its plaza belong to the ground it takes
			own = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var lo := fixed.position - own.position
		var hi := own.end - fixed.end
		var over := maxf(maxf(lo.x, lo.y), maxf(hi.x, hi.y))
		var short := -minf(minf(lo.x, lo.y), minf(hi.x, hi.y))
		assert_true(over <= MAX_OVER, "%s ragt %.2f m über sein Planungsmaß" % [key, over])
		assert_true(short <= MAX_SHORT, "%s bleibt %.2f m darunter" % [key, short])
