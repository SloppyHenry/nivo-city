extends RefCounted
## Starts a map for the measuring tools. An unknown folder falls back to the bundled map in the
## game; a measurement of the wrong map would go unnoticed, so it stops here.


## [param map]: "nivo", a folder name in `user://karten` or a whole path; false if it is missing.
static func begin(map: String) -> bool:
	var dir := "" if map == "nivo" else map
	if not dir.is_empty() and not dir.contains("/"):
		dir = MapLibrary.user_dir(dir)
	if not dir.is_empty() and not FileAccess.file_exists(dir.path_join(MapData.FILE)):
		print("Karte fehlt: %s" % dir)
		return false
	SaveLauncher.begin(dir)
	return true


## Id of the house to walk into nearest to [param at]; prints the nearest ones.
static func house_near(game: InteriorGame, at: Vector2) -> String:
	var found := []
	for i: int in game._ids.size():
		if game._ids[i].is_empty():
			continue
		var xf := game.streamer.site_transform(i)
		var d := Vector2(xf.origin.x, xf.origin.z).distance_to(at)
		found.append([d, game._ids[i], bool(game.streamer._sites[i].get("haus", false))])
	found.sort()
	for row: Array in found.slice(0, 5):
		print("COST house near ", row)
	for row: Array in found:
		if not row[2]:
			return row[1]
	return ""


## Place (in [param room]) with floor and head room on floor [param stock] nearest to [param at].
static func free_spot(room: InteriorRoom, stock: int, at: Vector2) -> Vector3:
	var want := room.to_local(Vector3(at.x, 0.0, at.y))
	var y := room.floor_y(stock)
	var space := room.get_world_3d().direct_space_state
	var best := room.door_point()
	var best_d := INF
	for x: int in range(-24, 25):
		for z: int in range(-24, 25):
			var p := Vector3(want.x + x * 0.5, y + 0.1, want.z + z * 0.5)
			var d := Vector2(x, z).length()
			if d >= best_d or not room.contains(room.to_global(p)):
				continue
			var from := room.to_global(p + Vector3.UP * 1.5)
			var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.0)
			if not space.intersect_ray(ray).is_empty():
				best = p
				best_d = d
	return best


## Out of the own apartment, where a new player starts: its window would go on drawing the city
## and keep the full models of the houses around itself.
static func go_out(tree: SceneTree) -> void:
	var home := indoors(tree).home
	var figure := (tree.current_scene.get_node("PlayerModeSwitch") as PlayerModeSwitch).avatar
	while home.busy:
		await tree.process_frame
	if home.is_inside():
		await home.leave(figure, home.entrance_door(figure.global_position))


static func indoors(tree: SceneTree) -> InteriorGame:
	for g: Node in tree.current_scene.find_children("*", "", true, false):
		if g is InteriorGame:
			return g
	return null
