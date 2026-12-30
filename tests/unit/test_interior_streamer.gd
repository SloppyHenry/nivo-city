extends "res://tests/test_case.gd"
## Which interiors stay loaded: the two nearest, and every one someone asked for.

const TOWER := "wolkenkratzer/wk_glas"
const AHEAD := Vector3.FORWARD
## Away from the origin: outside the scene tree a room measures its footprint from there, and
## the figure would count as standing in every one of them.
const HERE := Vector3(100, 0, 0)

var _streamer: InteriorStreamer


## Two houses at the figure's elbow, the third [param away] m down the street, all loaded in
## the same call (no threads), and an open apartment below the map.
func _street(away: float) -> int:
	InteriorGeneratedModel.prepare()
	_streamer = InteriorStreamer.new()
	_streamer.loader.use_threads = false
	_streamer.loader.catalog = InteriorCatalog.load_file()
	_streamer.loader.floor_ready.connect(_streamer._on_floor_ready)
	var door: Vector3 = _streamer.loader.catalog.entry(TOWER)["tueren"][0]["pos"]
	var third := -1
	for x: float in [0.0, 2.0, away]:
		third = _streamer.add_site(TOWER, Transform3D(Basis(), HERE + Vector3(x, 0, 0) - door))
	_streamer.open_instance(TOWER, 0, HERE)
	for i: int in 3:
		_streamer.update(HERE, AHEAD, float(i))
	return third


func _close() -> void:
	_streamer.loader.free()
	_streamer.free()


## The way out of an apartment waits for its hallway: loaded, but not among the nearest two, it
## was dropped in the same frame, and the screen stayed black until the time ran out.
func test_a_requested_hallway_stays_until_someone_is_there() -> void:
	var site := _street(30.0)
	assert_true(_streamer.room_of(site) == null, "not loaded by itself")
	_streamer.request_floor(site, 0)
	_streamer.update(HERE, AHEAD, 4.0)
	assert_true(_streamer.room_of(site) != null, "still there in the next frame")
	_streamer.request_floor(site, 3)
	_streamer.update(HERE, AHEAD, 5.0)
	var room := _streamer.room_of(site)
	assert_true(room != null and room.current_floor == 3, "the floor of the door")
	_streamer._index.hold(site, 0)
	_streamer.update(HERE, AHEAD, 6.0)
	assert_true(_streamer.room_of(site) == null, "nobody came: released again")
	_close()


## Farther off than any interior is kept, e.g. a home set far from where the figure stands.
func test_a_requested_far_house_outlasts_the_release_time() -> void:
	var site := _street(80.0)
	_streamer.request_floor(site, 0)
	for t: float in [4.0, 5.0, 12.0]:
		_streamer.update(HERE, AHEAD, t)
	assert_true(_streamer.room_of(site) != null, "kept while it is waited for")
	_streamer._index.hold(site, 0)
	for t: float in [13.0, 20.0]:
		_streamer.update(HERE, AHEAD, t)
	assert_true(_streamer.room_of(site) == null, "released afterwards")
	_close()
