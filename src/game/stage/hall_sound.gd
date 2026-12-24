class_name HallSound
extends Node
## The loudspeakers of a club or hall: the music of the house runs through an own bus with tone
## controls and effects while somebody has set the sound desk there ([StageLink]). Every change
## glides, and a limiter keeps the result from getting louder than the game's music.

const BUS := &"Saal"
const DIRECT := &"Music"
## Change per second: loudness and effects (0..1), tone (dB).
const PART_S := 1.2
const TONE_S := 18.0
const SILENT_DB := -60.0
## Bands of the equalizer that belong to a tone control.
const BANDS := {"bass": [0, 1], "mitten": [2, 3], "hoehen": [4, 5]}
const USUAL := {
	"laut": 1.0,
	"bass": 0.0,
	"mitten": 0.0,
	"hoehen": 0.0,
	"hall": 0.0,
	"echo": 0.0,
	"filter": 0.0,
}
const FILTER_HZ := Vector2(20000.0, 260.0)
const CEILING_DB := -1.0

var link: StageLink
var radio: Callable = func() -> RadioPlayer: return null
var outside: NightMusic
var _now := USUAL.duplicate()
var _tone := AudioEffectEQ6.new()
var _filter := AudioEffectLowPassFilter.new()
var _echo := AudioEffectDelay.new()
var _room := AudioEffectReverb.new()


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, DIRECT)
	var bus := AudioServer.get_bus_index(BUS)
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	_echo.feedback_active = true
	_echo.tap2_active = false
	_echo.tap1_delay_ms = 340.0
	_echo.feedback_delay_ms = 340.0
	_room.room_size = 0.85
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = CEILING_DB
	for effect: AudioEffect in [_tone, _filter, _echo, _room, limit]:
		AudioServer.add_bus_effect(bus, effect)
	_apply()


func _process(delta: float) -> void:
	var player: RadioPlayer = radio.call()
	var inside := player.house() if player != null else ""
	var house := inside if not inside.is_empty() else outside.house()
	var goal := USUAL.duplicate()
	goal.merge(link.sound(house) if not house.is_empty() else {}, true)
	var moved := false
	for key: String in USUAL:
		var speed := TONE_S if BANDS.has(key) else PART_S
		var next := move_toward(float(_now[key]), float(goal[key]), speed * delta)
		moved = moved or next != _now[key]
		_now[key] = next
	if moved:
		_apply()
	var through: bool = _now != USUAL
	if player != null:
		player.use_bus(BUS if through and not inside.is_empty() else DIRECT)
	var front := AudioServer.get_bus_index(NightMusic.BUS)
	if front >= 0:
		AudioServer.set_bus_send(front, BUS if through and inside.is_empty() else DIRECT)


func _apply() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	AudioServer.set_bus_volume_db(bus, maxf(linear_to_db(float(_now["laut"])), SILENT_DB))
	for key: String in BANDS:
		for band: int in BANDS[key]:
			_tone.set_band_gain_db(band, float(_now[key]))
	var cut := float(_now["filter"])
	_filter.cutoff_hz = FILTER_HZ.x * pow(FILTER_HZ.y / FILTER_HZ.x, cut)
	var back := float(_now["echo"])
	_echo.tap1_level_db = linear_to_db(maxf(back * 0.5, 0.001))
	_echo.feedback_level_db = linear_to_db(maxf(back * 0.4, 0.001))
	var room := float(_now["hall"])
	_room.wet = room * 0.45
	_room.dry = 1.0 - room * 0.35
	AudioServer.set_bus_effect_enabled(bus, 1, cut > 0.0)
	AudioServer.set_bus_effect_enabled(bus, 2, back > 0.0)
	AudioServer.set_bus_effect_enabled(bus, 3, room > 0.0)
