extends "res://tests/test_case.gd"
## The same map gives the same city, in a fresh process and when planned again. The subway
## stairs of the map were once unknown on the first run, and houses stood on them.


func test_first_plan_equals_the_second() -> void:
	# As in a fresh process: no map read, no stairs known.
	MapSource.reset()
	GroundOpenings.use(MapData.new())
	var first := _rows(CityBuildings.plan_all(CityBuildings.PLAN, false, false))
	var second := _rows(CityBuildings.plan_all(CityBuildings.PLAN, false, false))
	assert_true(GroundOpenings.count() > 0, "Treppen der Karte bekannt")
	assert_eq(first.size(), second.size(), "Gebäude")
	var differ := 0
	for i: int in mini(first.size(), second.size()):
		differ += int(first[i] != second[i])
	assert_eq(differ, 0, "abweichende Gebäude")


static func _rows(list: Array[GlbPlacement]) -> Array[String]:
	var out: Array[String] = []
	for p: GlbPlacement in list:
		out.append("%s/%s %s %s" % [p.group, p.model, p.transform, p.footprint])
	return out
