class_name InstrumentVoice
extends Node3D
## What one player plays on an organ or a piano, heard from its place in the room. Keys are held
## until [method set_held] leaves them out; then they fade quickly, so no tone hangs.

## Heard up to here (m).
const REACH: Dictionary = {InstrumentTones.ORGAN: 90.0, InstrumentTones.PIANO: 40.0}
const UNIT_SIZE: Dictionary = {InstrumentTones.ORGAN: 16.0, InstrumentTones.PIANO: 8.0}
## Time a released key takes to fall silent (s).
const RELEASE: Dictionary = {InstrumentTones.ORGAN: 0.14, InstrumentTones.PIANO: 0.22}
const MAX_TONES := 48
const LOWEST_DB := -60.0
const NONE := AudioStreamPlaybackPolyphonic.INVALID_ID

var kind := InstrumentTones.ORGAN
var stop := 0
## {key: stream id} of the held keys, and {stream id: share of its loudness} of the fading ones.
var _held: Dictionary[int, int] = {}
var _fading: Dictionary[int, float] = {}
var _player := AudioStreamPlayer3D.new()


static func make(of_kind: String) -> InstrumentVoice:
	var out := InstrumentVoice.new()
	out.name = "Instrument"
	out.kind = of_kind
	return out


func _ready() -> void:
	var stream := AudioStreamPolyphonic.new()
	stream.polyphony = MAX_TONES
	_player.stream = stream
	_player.bus = InstrumentTones.bus(kind)
	_player.max_distance = REACH[kind]
	_player.unit_size = UNIT_SIZE[kind]
	_player.attenuation_filter_cutoff_hz = 20500.0
	add_child(_player)
	_player.play()


## Exactly these keys are down from now on.
func set_held(notes: PackedInt32Array) -> void:
	for note: int in _held.keys():
		if not notes.has(note):
			_release(note)
	for note: int in notes:
		if not _held.has(note):
			_press(note)


## The keys that are down, from low to high.
func held() -> PackedInt32Array:
	var out := PackedInt32Array(_held.keys())
	out.sort()
	return out


## Other pipes: held keys go on with the new stop.
func set_stop(i: int) -> void:
	if i == stop:
		return
	stop = i
	var notes := held()
	set_held(PackedInt32Array())
	set_held(notes)


## Whether anything still sounds.
func is_sounding() -> bool:
	return not _held.is_empty() or not _fading.is_empty()


func _press(note: int) -> void:
	var play := _playback()
	var tone := InstrumentTones.tone(kind, note, stop)
	_held[note] = play.play_stream(tone) if play != null else NONE


func _release(note: int) -> void:
	if _held[note] != NONE:
		_fading[_held[note]] = 1.0
	_held.erase(note)


## null while the game has no sound.
func _playback() -> AudioStreamPlaybackPolyphonic:
	return (
		_player.get_stream_playback() as AudioStreamPlaybackPolyphonic if _player.playing else null
	)


func _process(delta: float) -> void:
	var play := _playback()
	for id: int in _fading.keys():
		_fading[id] -= delta / float(RELEASE[kind])
		if _fading[id] <= 0.0 or play == null or not play.is_stream_playing(id):
			if play != null:
				play.stop_stream(id)
			_fading.erase(id)
		else:
			play.set_stream_volume(id, maxf(linear_to_db(_fading[id] ** 2.0), LOWEST_DB))
