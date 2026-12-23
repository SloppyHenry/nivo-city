extends "res://tests/test_case.gd"
## Where a new player starts: at a door with room in front of it, not among shacks or in a
## back yard as long as the map has other homes ([ServerHomes]).


static func _house(group: String, at: Vector2) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = group
	p.model = "haus"
	p.transform.origin = Vector3(at.x, 0.0, at.y)
	p.footprint = ParkPlanner.rect_polygon(Rect2(at - Vector2(5, 5), Vector2(10, 10)))
	return p


func _homes(list: Array[GlbPlacement]) -> Array[Dictionary]:
	var map := MapTemplates.create(MapTemplates.KIND_CROSS, 1, 3, "Start")
	return ServerHomes.of(list, map)


func test_shacks_are_only_the_last_choice() -> void:
	var shack := _house("slums", Vector2(40, 40))
	var good := _house("haeuser", Vector2(-40, 40))
	var starts := ServerHomes.starts(_homes([shack, good]))
	assert_eq(starts.size(), 1)
	assert_true(str(starts[0]["id"]).begins_with("haeuser/"), str(starts[0]["id"]))
	assert_eq(ServerHomes.starts(_homes([shack])).size(), 1, "sonst gäbe es keinen Start")


func test_a_blocked_door_is_no_start() -> void:
	var home := _house("haeuser", Vector2(40, 100))
	var door: Dictionary = _homes([home])[0]
	var out := Vector2(sin(float(door["yaw"])), cos(float(door["yaw"])))
	var before := _house("laden", Vector2(40, 100) + out * 11.5)
	var free := _house("haeuser", Vector2(-40, 100))
	var starts := ServerHomes.starts(_homes([home, before, free]))
	assert_eq(starts.size(), 1)
	assert_almost_eq(float(starts[0]["x"]), -40.0, 0.01)
