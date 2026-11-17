extends "res://tests/test_case.gd"
## Tests für BuildPool (T1.1): Thread-Roundtrip, threaded == direct, MAX_IN_FLIGHT.

const MAP_PATH := "res://resources/world/world_map.json"

var _field: HeightField = null
var _uses: LandUseMap = null


## Höhenfeld und Landnutzung einmal laden; werden nur gelesen.
func before_each() -> void:
	if _field == null:
		_field = HeightField.load_file()
		_uses = LandUseMap.from_map(WorldMapData.load_file(MAP_PATH))
	assert_true(_field != null and _uses != null, "Kartendaten fehlen.")


func test_submit_take_roundtrip() -> void:
	var pool := BuildPool.new()
	pool.setup(func(k: int) -> int: return k * 2)
	assert_true(pool.submit(21))
	_wait_for(pool, 21)
	assert_eq(pool.take(21), 42)
	assert_eq(pool.take(21), null)


func test_threaded_tile_identical_to_direct() -> void:
	var f := _field
	var u := _uses
	var entries: Array = [[Vector2(0, 0), 16], [Vector2(256, 0), 8], [Vector2(-512, 256), 32]]
	for entry: Array in entries:
		var origin: Vector2 = entry[0]
		var step: int = entry[1]
		var direct: TerrainMesher.Tile = TerrainMesher.build_tile(f, u, origin, step)
		var pool := BuildPool.new()
		pool.setup(
			func(k: Array) -> TerrainMesher.Tile: return TerrainMesher.build_tile(f, u, k[0], k[1])
		)
		assert_true(pool.submit([origin, step]))
		_wait_for(pool, [origin, step])
		var threaded: TerrainMesher.Tile = pool.take([origin, step])
		assert_true(threaded.verts.size() > 0, "Kachel hat Eckpunkte: %s" % str(origin))
		assert_eq(threaded.verts.size(), direct.verts.size())
		assert_true(threaded.verts == direct.verts, "verts gleich: %s" % str(origin))
		assert_true(threaded.normals == direct.normals, "normals gleich: %s" % str(origin))
		assert_true(threaded.colors == direct.colors, "colors gleich: %s" % str(origin))


func test_max_in_flight_limits_submits() -> void:
	var pool := BuildPool.new()
	pool.setup(
		func(k: int) -> int:
			var s := 0
			for i: int in 3000000:
				s += i
			return s + k
	)
	assert_true(pool.submit(1))
	assert_true(pool.submit(2))
	assert_false(pool.submit(3))
	assert_eq(pool.in_flight(), 2)
	pool.wait_all()
	assert_true(pool.has_result(1))
	assert_true(pool.has_result(2))


func test_wait_all_completes_tasks() -> void:
	var pool := BuildPool.new()
	pool.setup(func(k: int) -> int: return k + 1)
	assert_true(pool.submit(7))
	pool.wait_all()
	assert_true(pool.has_result(7))
	assert_eq(pool.take(7), 8)


## Busy-Wait bis [key] ein Ergebnis hat (Worker-Threads laufen nebenher).
func _wait_for(pool: BuildPool, key: Variant) -> void:
	var tries := 0
	while not pool.has_result(key) and tries < 5000000:
		tries += 1
	assert_true(pool.has_result(key), "Ergebnis kam nicht an: %s" % str(key))
