extends SceneTree
## Walks through the whole furnished concert arena with the player's own steps
## ([InteriorBody]): spreads out from the forecourt over a grid and tells which places can be
## reached on foot.
##   godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/npc/arena_wege.gd
## End: "ARENA WEGE ok|FEHLER".

const GRID := 0.4
## Levels closer together than this count as the same place (m).
const LEVEL := 0.6
const START := Vector3(0.5, 0.0, -78.0)
const NEAR := 0.7
const SAME_FLOOR := 0.45
const WAYS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
## Places in the hall's space, as in the walking test of the model.
## Not among them: the lift, whose doors stay shut until it runs. The front toilets are tested
## between cubicles and basins: the point of the model lies inside a cubicle of the furniture.
const GOALS := {
	"Foyer": Vector3(0.00, 0.00, -60.00),
	"Foyer Seite links": Vector3(36.00, 0.00, -48.00),
	"Galerie Mitte": Vector3(0.00, 6.20, -50.00),
	"Galerie Seite": Vector3(-36.00, 6.20, -38.50),
	"Umgang vorn": Vector3(0.00, 0.00, -43.50),
	"Saal": Vector3(0.00, 0.00, -14.00),
	"Pult": Vector3(0.00, 0.60, -7.00),
	"Nebenbühne": Vector3(0.00, 1.80, 7.00),
	"Bühne": Vector3(0.00, 1.80, 30.00),
	"hinter LED-Wand": Vector3(0.00, 1.80, 39.20),
	"Rangweg": Vector3(0.00, 6.20, -26.90),
	"Rang oben": Vector3(0.00, 10.70, -34.40),
	"Rang unten": Vector3(0.00, 1.20, -18.40),
	"Logenempfang": Vector3(0.00, 11.70, -36.60),
	"Logenflur": Vector3(0.00, 11.70, -43.50),
	"Backstage": Vector3(0.00, 0.00, 46.00),
	"Lieferhof": Vector3(0.00, 0.00, 59.00),
	"Loge 0": Vector3(-40.10, 11.70, 16.73),
	"Loge 1": Vector3(-40.10, 11.70, 8.19),
	"Loge 2": Vector3(-40.10, 11.70, -0.36),
	"Loge 3": Vector3(-40.10, 11.70, -8.90),
	"Loge 4": Vector3(-39.24, 11.70, -17.16),
	"Loge 5": Vector3(-36.19, 11.70, -24.84),
	"Loge 6": Vector3(-31.16, 11.70, -31.41),
	"Loge 7": Vector3(-24.54, 11.70, -36.36),
	"Loge 8": Vector3(-16.82, 11.70, -39.32),
	"Loge 9": Vector3(-8.54, 11.70, -40.10),
	"Loge 11": Vector3(8.54, 11.70, -40.10),
	"Loge 12": Vector3(16.82, 11.70, -39.32),
	"Loge 13": Vector3(24.54, 11.70, -36.36),
	"Loge 14": Vector3(31.16, 11.70, -31.41),
	"Loge 15": Vector3(36.19, 11.70, -24.84),
	"Loge 16": Vector3(39.24, 11.70, -17.16),
	"Loge 17": Vector3(40.10, 11.70, -8.90),
	"Loge 18": Vector3(40.10, 11.70, -0.36),
	"Loge 19": Vector3(40.10, 11.70, 8.19),
	"Loge 20": Vector3(40.10, 11.70, 16.73),
	"Einlassgasse": Vector3(-1.60, 0.00, -78.00),
	"Neben Lkw": Vector3(-3.00, 0.00, 66.00),
	"Umgang rechts": Vector3(43.50, 0.00, 0.00),
	"WC rechts hinten": Vector3(36.00, 0.00, 8.00),
	"WC rechts vorn": Vector3(36.00, 0.00, 1.20),
	"Garderobe WC rechts": Vector3(27.00, 0.00, 46.00),
	"Galerie rechts": Vector3(43.50, 6.20, 0.00),
	"Logenflur rechts": Vector3(43.50, 11.70, 0.00),
	"Rang rechts oben": Vector3(34.40, 10.70, 5.30),
	"Rang rechts unten": Vector3(18.40, 1.20, 5.30),
	"Rang rechts hinten": Vector3(27.00, 6.20, 20.00),
	"Seitenbühne rechts": Vector3(30.00, 0.00, 30.00),
	"Garderobe unten rechts": Vector3(23.80, 0.00, 46.50),
	"Garderobe oben rechts": Vector3(23.80, 5.00, 46.50),
	"Notausgang rechts vorn": Vector3(49.50, 0.00, -4.00),
	"Notausgang rechts hinten": Vector3(49.50, 0.00, 13.00),
	"Umgang links": Vector3(-43.50, 0.00, 0.00),
	"WC links hinten": Vector3(-36.00, 0.00, 8.00),
	"WC links vorn": Vector3(-36.00, 0.00, 1.20),
	"Garderobe WC links": Vector3(-27.00, 0.00, 46.00),
	"Galerie links": Vector3(-43.50, 6.20, 0.00),
	"Logenflur links": Vector3(-43.50, 11.70, 0.00),
	"Rang links oben": Vector3(-34.40, 10.70, 5.30),
	"Rang links unten": Vector3(-18.40, 1.20, 5.30),
	"Rang links hinten": Vector3(-27.00, 6.20, 20.00),
	"Seitenbühne links": Vector3(-30.00, 0.00, 30.00),
	"Garderobe unten links": Vector3(-23.80, 0.00, 46.50),
	"Garderobe oben links": Vector3(-23.80, 5.00, 46.50),
	"Notausgang links vorn": Vector3(-49.50, 0.00, -4.00),
	"Notausgang links hinten": Vector3(-49.50, 0.00, 13.00),
}


func _initialize() -> void:
	var hall := ArenaHall.new()
	root.add_child(hall)
	hall.build((load(BuildingAssets.path(Arena.MODEL)) as PackedScene).instantiate() as Node3D)
	for room: Node in hall.find_children("Moebel*", "HouseFurniture", true, false):
		while (room as HouseFurniture).waiting() > 0:
			await process_frame
		print("ARENA %s: %d Gruppen" % [room.get_parent().name, (room as HouseFurniture).hung])
	for i: int in 3:
		await physics_frame
	var t0 := Time.get_ticks_msec()
	var seen := _spread(hall.get_world_3d().direct_space_state)
	print("ARENA %d Stellen, %.0f s" % [seen.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	var missing := PackedStringArray()
	for label: String in GOALS:
		if not _reached(seen, GOALS[label]):
			missing.append(
				"%s %s, nächste Stelle %s" % [label, GOALS[label], _nearest(seen, GOALS[label])]
			)
	for line: String in missing:
		print("  ZU  ", line)
	print("ARENA %d von %d Zielen" % [GOALS.size() - missing.size(), GOALS.size()])
	print("ARENA WEGE %s" % ("ok" if missing.is_empty() else "FEHLER"))
	quit()


## All places the player gets to: {cell: position}.
func _spread(space: PhysicsDirectSpaceState3D) -> Dictionary[Vector3i, Vector3]:
	var seen: Dictionary[Vector3i, Vector3] = {_cell(START): START}
	var queue: Array[Vector3] = [START]
	var next := 0
	while next < queue.size():
		var from := queue[next]
		next += 1
		for way: Vector3 in WAYS:
			var at := InteriorBody.move(space, from, from + way * GRID)
			if seen.has(_cell(at)) or not Arena.LOT.has_point(Vector2(at.x, at.z)):
				continue
			seen[_cell(at)] = at
			queue.append(at)
	return seen


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / GRID), roundi(p.y / LEVEL), roundi(p.z / GRID))


static func _reached(seen: Dictionary[Vector3i, Vector3], goal: Vector3) -> bool:
	return seen.values().any(
		func(p: Vector3) -> bool:
			var flat := Vector2(p.x - goal.x, p.z - goal.z).length()
			return flat < NEAR and absf(p.y - goal.y) < SAME_FLOOR
	)


static func _nearest(seen: Dictionary[Vector3i, Vector3], goal: Vector3) -> Vector3:
	var best := START
	for p: Vector3 in seen.values():
		if p.distance_squared_to(goal) < best.distance_squared_to(goal):
			best = p
	return best
