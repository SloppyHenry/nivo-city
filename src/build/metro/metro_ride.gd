class_name MetroRide
extends RefCounted
## Brings the subway of the game world in step with the edited map (stairs in the pavement,
## stations, trains), and starts the test ride at the stairs of the nearest station.

## Ground within this distance of a staircase is cut anew (m).
const AROUND := 6.0
## The figure starts this far in front of the stairs (m).
const BEFORE := 2.0

## The world still shows an older subway.
var stale := false
## Duration of the last renewal in ms.
var last_ms := 0.0
## Where the figure stands after switching to play: {pos, yaw}; {} = no test ride.
var _spot := {}


## Rebuilds the subway of the world if the map's changed since.
func renew(m: BuildMode) -> void:
	if not stale:
		return
	stale = false
	var t0 := Time.get_ticks_usec()
	var spots := GroundOpenings.places()
	MetroLayout.forget()
	GroundOpenings.forget()
	GroundOpenings.use(m.map)
	for p: Vector2 in GroundOpenings.places():
		if not spots.has(p):
			spots.append(p)
	_cut(m, spots)
	_swap(m)
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Starts at the open stairs nearest to [param near]; false if there are none.
func start(m: BuildMode, near: Vector2) -> bool:
	stale = true
	renew(m)
	var best: MetroLayout.Shaft = null
	var layout := MetroLayout.of(m.map)
	for s: MetroLayout.Shaft in layout.shafts if layout != null else []:
		if s.used and (best == null or _far(s, near) < _far(best, near)):
			best = s
	if best == null:
		return false
	var front := best.xf * Vector3(0.0, 0.0, -MetroLayout.OPENING.y * 0.5 - BEFORE)
	var down := best.xf.basis.z
	_spot = {"pos": Vector2(front.x, front.z), "yaw": atan2(down.x, down.z)}
	BuildPlayer.here_return = {"spot": m.cam.target, "height": m.cam.height}
	if not m.b6.request_play():
		_spot = {}
		BuildPlayer.here_return = {}
		return false
	return true


## The game runs now: puts the figure in front of the stairs.
func arrive(modes: PlayerModeSwitch) -> void:
	if _spot.is_empty():
		return
	# The car stays where it is: `put` would park it at the stairs.
	if modes.mode == PlayerModeSwitch.Mode.AUTO:
		modes.leave_car()
	modes.put(_spot["pos"] as Vector2, float(_spot["yaw"]), PlayerModeSwitch.Mode.FUSS)
	_spot = {}


static func _far(s: MetroLayout.Shaft, p: Vector2) -> float:
	return Vector2(s.xf.origin.x, s.xf.origin.z).distance_to(p)


## Streets, terrain, block ground and paving near [param spots] get their openings, or close them.
static func _cut(m: BuildMode, spots: PackedVector2Array) -> void:
	var tiles := {}
	var road_tiles := {}
	for p: Vector2 in spots:
		var box := Rect2(p, Vector2.ZERO).grow(AROUND)
		for t: Vector2i in m.terrain.field.tiles_in(box):
			tiles[t] = true
		for corner: Vector2 in [box.position, box.end]:
			for q: Vector2 in [corner, Vector2(corner.x, box.end.y), Vector2(box.end.x, corner.y)]:
				road_tiles[RoadStore.tile_of_cell(RoadStore.cell_of(q))] = true
	if spots.is_empty():
		return
	m.terrain.view.refresh(tiles.keys())
	if m.roads.store.is_ready():
		m.roads.store.flush(road_tiles.keys())
	var life := _life(m)
	if life.ground != null:
		life.ground.show_ground(life.ground.data)
	# Paving between houses and sidewalk ([BuildingApron]).
	for n: Node in m.terrain.view.get_parent().find_children("Vorplatz", "", true, false):
		var houses := n.get_parent() as CityBuildings
		if houses != null:
			(n as MeshInstance3D).mesh = BuildingApron.mesh(houses.placements)


## A new [MetroWorld] in place of the old one, and solid railings.
static func _swap(m: BuildMode) -> void:
	var scene := m.terrain.view.get_parent() as Node3D
	var world := m.get_parent()
	var old := scene.get_node_or_null("UBahn") as MetroWorld
	var clock := Callable()
	if old != null:
		clock = old.clock
		scene.remove_child(old)
		old.queue_free()
	var client := world.get_node_or_null("GameClient") as GameClient
	if not clock.is_valid() and client != null:
		clock = func() -> float: return client.server_time.seconds
	var interiors := world.get_node_or_null("InteriorGame") as InteriorGame
	if interiors == null:
		return
	interiors.metro = null
	interiors.others.metro = MetroWorld.attach(scene, interiors, clock)
	CitySolids.refresh(_life(m), null)


static func _life(m: BuildMode) -> CityLife:
	return m.terrain.view.get_parent().get_node("CityLife") as CityLife
