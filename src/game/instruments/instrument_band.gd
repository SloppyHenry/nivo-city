class_name InstrumentBand
extends Node3D
## Organs and pianos of the other players, and what the own one tells them ([InstrumentMessage]).
## Changes travel in small bundles with their times and sound a moment later in the same rhythm.

## A bundle goes out at most this often (s); the listeners play it this much later (ms).
const SEND_EVERY := 0.09
const DELAY_MS := 220
## Listeners who are off by more start anew (ms).
const DRIFT_MS := 600
## The hands stay on the keys this long after the last tone (s).
const HANDS_S := 1.6
## Organ pipes: how high above the foot of the case the sound comes from (m).
const PIPES_UP := 3.0

var use: NightUse
## {player id: {voice, off (ms), due: [[ms, notes], …]}}.
var _others: Dictionary[String, Dictionary] = {}
var _log: Array = []
var _stop := 0
var _wait := 0.0
var _hands: Dictionary[String, float] = {}
var _fading: Array[InstrumentVoice] = []


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and not _log.is_empty():
		_wait = SEND_EVERY
		_send()
	for who: String in _others.keys():
		_run(who)
	for who: String in _hands.keys():
		_hands[who] -= delta
		use.set_playing(who, _hands[who] > 0.0)
		if _hands[who] <= 0.0:
			_hands.erase(who)
	for voice: InstrumentVoice in _fading.duplicate():
		if not voice.is_sounding():
			_fading.erase(voice)
			voice.queue_free()


## The own keys changed; the others learn it with the next bundle.
func tell(notes: PackedInt32Array, stop: int) -> void:
	_stop = stop
	_log.append([Time.get_ticks_msec(), notes])


## [param who] plays right now: hands on the keys.
func playing(who: String, sounds: bool) -> void:
	if sounds:
		_hands[who] = HANDS_S


## Lets [param voice] fall silent and then removes it.
func fade_out(voice: InstrumentVoice) -> void:
	voice.set_held(PackedInt32Array())
	_fading.append(voice)


## Where instrument [param stand] of [param v] sounds: the nearest organ case, else the seat.
func place_of(v: NightVenues.Venue, stand: int) -> Vector3:
	var seat: Vector3 = v.stands[stand]["polster"]
	var at := Vector3.INF
	var model := use.life.model_of(v)
	if model != null and str(v.stands[stand]["instrument"]) == InstrumentTones.ORGAN:
		at = HouseList.nearest(model.pieces, "orgelprospekt_", seat)
	return v.xf * (seat + Vector3.UP * 0.6 if at == Vector3.INF else at + Vector3.UP * PIPES_UP)


## The server's `nacht_klang`.
func take(msg: Dictionary) -> void:
	if str(msg.get("typ", "")) != InstrumentMessage.NACHT_KLANG:
		return
	var who := str(msg["wer"])
	var v := use.venues.venue(str(msg["haus"]))
	var stand := int(msg["platz"])
	if v == null or stand < 0 or stand >= v.stands.size():
		return
	if not _others.has(who):
		var kind := str(v.stands[stand].get("instrument", ""))
		if kind.is_empty() or not InstrumentTones.available():
			return
		var voice := InstrumentVoice.make(kind)
		voice.position = place_of(v, stand)
		add_child(voice)
		InstrumentTones.prepare(kind, int(msg["register"]))
		_others[who] = {"voice": voice, "off": INF, "due": []}
	var there := _others[who]
	var sent := int(msg["zeit"])
	var off := float(Time.get_ticks_msec() - sent + DELAY_MS)
	if absf(float(there["off"]) - off) > DRIFT_MS:
		there["off"] = off
	(there["voice"] as InstrumentVoice).set_stop(int(msg["register"]))
	for step: Array in InstrumentMessage.decode(str(msg["ablauf"])):
		(there["due"] as Array).append([sent + int(step[0]) + int(there["off"]), step[1]])


func _run(who: String) -> void:
	var there := _others[who]
	var voice: InstrumentVoice = there["voice"]
	var due: Array = there["due"]
	while not due.is_empty() and int(due[0][0]) <= Time.get_ticks_msec():
		voice.set_held((due.pop_front() as Array)[1])
	playing(who, voice.is_sounding())
	if not use.sits_at_instrument(who):
		_others.erase(who)
		fade_out(voice)


func _send() -> void:
	var steps := _log
	_log = []
	use.client.request(
		func(id: int, me: String) -> Dictionary: return InstrumentMessage.play(id, me, _stop, steps)
	)
