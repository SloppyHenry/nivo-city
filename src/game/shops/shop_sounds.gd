class_name ShopSounds
extends Node
## The few sounds of the shops on the SFX bus: door chime when entering, till after a
## purchase, a clunk at the vending machine.

enum { BELL, TILL, CLUNK }

const PATHS: Array[String] = [SoundPaths.SHOP_BELL, SoundPaths.SHOP_TILL, SoundPaths.VENDING_CLUNK]

const ALARM_TIMES := 3
const ALARM_GAP := 0.28
const ALARM_PITCH := 1.7
const ALARM_LOUDER := 5.0

var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for path: String in PATHS:
		var p := AudioStreamPlayer.new()
		p.stream = load(path) as AudioStream
		p.bus = &"SFX"
		p.volume_db = SoundPaths.SHOP_DB
		add_child(p)
		_players.append(p)


## Plays [param which] ([constant BELL], [constant TILL], [constant CLUNK]).
func play(which: int) -> void:
	if which >= 0 and which < _players.size() and _players[which].stream != null:
		_players[which].play()


## The gate at the door: three short high chimes.
func alarm() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _players[BELL].stream
	p.bus = &"SFX"
	p.volume_db = SoundPaths.SHOP_DB + ALARM_LOUDER
	p.pitch_scale = ALARM_PITCH
	add_child(p)
	for i: int in ALARM_TIMES:
		p.play()
		await get_tree().create_timer(ALARM_GAP).timeout
	p.queue_free()
