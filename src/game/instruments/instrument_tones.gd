class_name InstrumentTones
extends RefCounted
## The keys of organ and piano as sounds, made once by the native library ([code]klang[/code])
## and kept. [method prepare] makes a whole stop in the background; a key pressed before that is
## made at once (a few milliseconds).

const NATIVE := &"KlangNative"
const ORGAN := "orgel"
const PIANO := "klavier"
## Buses with the room: a church for the organ, a hall for the piano.
const BUSES: Dictionary = {ORGAN: &"Orgel", PIANO: &"Klavier"}
const CEILING_DB := -4.0
const STOPS: PackedStringArray = ["Flöten", "Prinzipal", "Volles Werk"]

static var _tones: Dictionary[String, AudioStreamWAV] = {}
static var _asked: Dictionary[String, bool] = {}
static var _mutex := Mutex.new()


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Number of stops of [param kind].
static func stops(kind: String) -> int:
	return STOPS.size() if kind == ORGAN else 1


## First and last key (MIDI numbers).
static func keys() -> Vector2i:
	return ClassDB.class_call_static(NATIVE, &"range")


static func tone(kind: String, note: int, stop: int) -> AudioStreamWAV:
	var id := "%s%d_%d" % [kind, stop, note]
	_mutex.lock()
	var out: AudioStreamWAV = _tones.get(id)
	_mutex.unlock()
	if out == null:
		out = _make(kind, note, stop)
		_mutex.lock()
		_tones[id] = out
		_mutex.unlock()
	return out


## Makes all keys of a stop in the background, the middle ones first.
static func prepare(kind: String, stop: int) -> void:
	var id := "%s%d" % [kind, stop]
	if _asked.has(id) or not available():
		return
	_asked[id] = true
	var span := keys()
	var middle := (span.x + span.y) / 2
	var order := range(span.x, span.y + 1)
	order.sort_custom(func(a: int, b: int) -> bool: return absi(a - middle) < absi(b - middle))
	WorkerThreadPool.add_group_task(
		func(i: int) -> void: tone(kind, order[i], stop),
		span.y - span.x + 1,
		2,
		false,
		"Instrument " + id
	)


## Pieces that play by themselves: [{id, titel, komponist, register}].
static func pieces(kind: String) -> Array:
	return JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"pieces", kind))) as Array


## Tones of piece [param id]: start (s), end (s) and key, three numbers each.
static func score(id: String) -> PackedFloat32Array:
	return ClassDB.class_call_static(NATIVE, &"score", id)


## The bus of [param kind], made on first use; goes into the sound effects.
static func bus(kind: String) -> StringName:
	var title: StringName = BUSES[kind]
	if AudioServer.get_bus_index(title) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, title)
		AudioServer.set_bus_send(i, &"SFX")
		var room := AudioEffectReverb.new()
		var church := kind == ORGAN
		room.room_size = 0.92 if church else 0.55
		room.damping = 0.3 if church else 0.6
		room.spread = 1.0
		room.predelay_msec = 45.0 if church else 15.0
		room.wet = 0.34 if church else 0.14
		room.dry = 0.85
		room.hipass = 0.1
		AudioServer.add_bus_effect(i, room)
		# Many keys at once must not clip.
		var top := AudioEffectHardLimiter.new()
		top.ceiling_db = CEILING_DB
		AudioServer.add_bus_effect(i, top)
	return title


static func _make(kind: String, note: int, stop: int) -> AudioStreamWAV:
	var raw: Dictionary = ClassDB.class_call_static(NATIVE, &"tone", kind, note, stop)
	var out := AudioStreamWAV.new()
	out.format = LoopPlayer.FORMAT_PCM_16 as AudioStreamWAV.Format
	out.mix_rate = int(ClassDB.class_call_static(NATIVE, &"rate"))
	out.data = raw["daten"]
	if int(raw["schleife"]) >= 0:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_begin = int(raw["schleife"])
		out.loop_end = out.data.size() / LoopPlayer.BYTES_PER_SAMPLE
	return out
