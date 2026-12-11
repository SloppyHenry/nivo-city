class_name TerrainGenerator
extends RefCounted
## Own terrain generator: seed plus sliders for hills, mountains and valleys.
## Computes in bands in the [WorkerThreadPool] (own noise objects and buffer per band),
## reports progress and only applies the result in [method finish].

## Heights in m at slider 1.0.
const HILL_AMP := 14.0
const MOUNTAIN_AMP := 90.0
const VALLEY_DEPTH := 18.0
## Water line: below it the cell becomes water.
const SEA := -1.0
## Rows per band.
const BAND := 16

var seed_value := 1
var hills := 0.5
var mountains := 0.3
var valleys := 0.4

var _field: HeightField
var _task := -1
var _done := 0
var _mutex := Mutex.new()
var _heights: Array = []
var _water: Array = []
var _soil: Array = []
var _bands := 0
var _t0 := 0
## Duration of the last run in ms.
var last_ms := 0.0


## Starts the computation for [target] in the background.
func start(target: HeightField) -> void:
	assert(_task < 0, "Generator läuft schon")
	_field = target
	_bands = ceili(float(target.rows) / BAND)
	_heights = []
	_heights.resize(_bands)
	_water = []
	_water.resize(_bands)
	_soil = []
	_soil.resize(_bands)
	_done = 0
	_t0 = Time.get_ticks_usec()
	_task = WorkerThreadPool.add_group_task(_band, _bands, -1, true, "Gelaende-Generator")


func is_running() -> bool:
	return _task >= 0


func is_done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_group_task_completed(_task)


## Share 0..1 of the finished bands.
func progress() -> float:
	_mutex.lock()
	var n := _done
	_mutex.unlock()
	return float(n) / float(maxi(_bands, 1))


## Waits (if needed), writes the result into the grid and returns it; null without a run.
func finish() -> HeightField:
	if _task < 0:
		return null
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	var f := _field
	var at := 0
	for b: int in _bands:
		var h: PackedFloat32Array = _heights[b]
		for i: int in h.size():
			f.heights[at + i] = h[i]
		for i: int in h.size():
			f.water[at + i] = (_water[b] as PackedByteArray)[i]
			f.soil[at + i] = (_soil[b] as PackedByteArray)[i]
		at += h.size()
	f.mark_range(Rect2i(0, 0, f.cols, f.rows))
	last_ms = float(Time.get_ticks_usec() - _t0) / 1000.0
	return f


## Beenden: laufende Aufgabe abwarten, Ergebnis verwerfen.
func abandon() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1


func _noise(kind: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value * 31 + kind
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	return n


func _band(band: int) -> void:
	var f := _field
	var z0 := band * BAND
	var z1 := mini(z0 + BAND, f.rows)
	if ClassDB.class_exists(&"TerrainGenNative"):
		var res: Dictionary = ClassDB.class_call_static(
			&"TerrainGenNative",
			&"generate_band",
			f.cols,
			z0,
			z1,
			f.origin,
			f.cell,
			seed_value,
			Vector3(hills, mountains, valleys),
			Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT)
		)
		_heights[band] = res["heights"]
		_water[band] = res["water"]
		_soil[band] = res["soil"]
		_mutex.lock()
		_done += 1
		_mutex.unlock()
		return
	var hill := _noise(1, 1.0 / 350.0, 4)
	var peaks := _noise(2, 1.0 / 900.0, 5)
	var valley := _noise(3, 1.0 / 1100.0, 3)
	var detail := _noise(4, 1.0 / 90.0, 2)
	var soil_n := _noise(5, 1.0 / 400.0, 2)
	var h := PackedFloat32Array()
	var w := PackedByteArray()
	var s := PackedByteArray()
	h.resize((z1 - z0) * f.cols)
	w.resize(h.size())
	s.resize(h.size())
	var at := 0
	for iz: int in range(z0, z1):
		for ix: int in f.cols:
			var p := f.center_of(ix, iz)
			var y := _height(p, hill, peaks, valley, detail)
			h[at] = y
			w[at] = 1 if y < SEA else 0
			s[at] = _soil_for(y, soil_n.get_noise_2d(p.x, p.y))
			at += 1
	_heights[band] = h
	_water[band] = w
	_soil[band] = s
	_mutex.lock()
	_done += 1
	_mutex.unlock()


func _height(
	p: Vector2, hill: FastNoiseLite, peaks: FastNoiseLite, val: FastNoiseLite, det: FastNoiseLite
) -> float:
	var y := hill.get_noise_2d(p.x, p.y) * HILL_AMP * hills
	var m := clampf((peaks.get_noise_2d(p.x, p.y) + 0.1) / 0.5, 0.0, 1.3)
	y += m * m * MOUNTAIN_AMP * mountains
	y += det.get_noise_2d(p.x, p.y) * 1.5 * (hills + mountains)
	var ridge := 1.0 - absf(val.get_noise_2d(p.x, p.y)) * 2.0
	y -= pow(maxf(ridge, 0.0), 3.0) * VALLEY_DEPTH * valleys
	return clampf(y, HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT)


static func _soil_for(y: float, n: float) -> int:
	if y > 55.0:
		return HeightField.Soil.OEDLAND
	if y > 12.0 and n > -0.1:
		return HeightField.Soil.WALD
	if n > 0.25:
		return HeightField.Soil.FELD
	return HeightField.Soil.WIESE
