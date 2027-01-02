extends "res://tests/test_case.gd"
## The fixed footprints belong to models that exist and stay close to them ([PlanRects]).

## A model may reach this far past its fixed rectangle (m).
const MAX_OVER := 0.25
## and stay this far behind it; more needs a model name of its own.
const MAX_SHORT := 2.5
## A [constant BuildingEntrances.DOOR] this close to the edge has its canopy and steps outside (m).
const AT_EDGE := 0.3


func test_fixed_rects_stay_close_to_their_models() -> void:
	assert_true(PlanRects.keys().size() > 0, "Planungsmaße geladen")
	for key: String in PlanRects.keys():
		assert_true(BuildingAssets.exists(key), key)
		var fixed := PlanRects.of(key)
		assert_eq(BuildingAssets.rect(key), fixed, key)
		var box := BuildingAssets.aabb(key)
		var own := BuildingEntrances.body_rect(box, _at_edge(BuildingAssets.entrances(key), fixed))
		if RideModel.known(key):  # its stairs and its plaza belong to the ground it takes
			own = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var lo := fixed.position - own.position
		var hi := own.end - fixed.end
		var over := maxf(maxf(lo.x, lo.y), maxf(hi.x, hi.y))
		var short := -minf(minf(lo.x, lo.y), minf(hi.x, hi.y))
		assert_true(over <= MAX_OVER, "%s ragt %.2f m über sein Planungsmaß" % [key, over])
		assert_true(short <= MAX_SHORT, "%s bleibt %.2f m darunter" % [key, short])


## [param entrances] with the doors on the edge of [param fixed] counting like any other entrance:
## what stands in front of them is no building.
func _at_edge(entrances: Array[Dictionary], fixed: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in entrances:
		var pos: Vector3 = e["pos"]
		var dir: Vector2 = e["dir"]
		var edge := fixed.end if dir.x + dir.y > 0.0 else fixed.position
		var gap := absf((Vector2(pos.x, pos.z) - edge).dot(dir))
		out.append(e.merged({"art": "haus"}, true) if gap <= AT_EDGE else e)
	return out
