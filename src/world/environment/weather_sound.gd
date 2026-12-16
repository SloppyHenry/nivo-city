class_name WeatherSound
extends Node
## Sounds of the weather: rain and wind loops that swell with the weather and
## thunder a few seconds after a lightning flash ([WeatherView]). Ambience bus.

const BUS := &"Ambience"
## Below this the loops are silent (dB).
const SILENT_DB := -60.0
## Thunder follows the flash after this many seconds (distance of the strike).
const THUNDER_DELAY := Vector2(0.6, 3.5)

var _rain := LoopPlayer.new()
var _wind := LoopPlayer.new()
var _thunder := AudioStreamPlayer.new()
var _pending: Array[float] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_child(_rain)
	add_child(_wind)
	add_child(_thunder)
	_rain.start_loop(SoundPaths.RAIN, BUS, SILENT_DB)
	_wind.start_loop(SoundPaths.WIND, BUS, SILENT_DB)
	_thunder.stream = load(SoundPaths.THUNDER) as AudioStream
	_thunder.bus = BUS
	_thunder.volume_db = SoundPaths.THUNDER_DB


## Loudness from the current weather: [param rain] and [param wind] 0..1.
func show_weather(rain: float, wind: float) -> void:
	_rain.volume_db = level(rain, SoundPaths.RAIN_DB)
	_wind.volume_db = level(wind * wind, SoundPaths.WIND_DB)


## A flash was seen: thunder rolls in a moment later.
func flash() -> void:
	_pending.append(_rng.randf_range(THUNDER_DELAY.x, THUNDER_DELAY.y))


func _process(delta: float) -> void:
	for i: int in range(_pending.size() - 1, -1, -1):
		_pending[i] -= delta
		if _pending[i] <= 0.0:
			_pending.remove_at(i)
			_thunder.pitch_scale = _rng.randf_range(0.8, 1.15)
			_thunder.play()


## dB for [param amount] 0..1 at full level [param full_db].
static func level(amount: float, full_db: float) -> float:
	if amount <= 0.01:
		return SILENT_DB
	return maxf(full_db + linear_to_db(amount), SILENT_DB)
