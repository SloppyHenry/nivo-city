class_name ShopSounds
extends Node
## The few sounds of the shops on the SFX bus: door chime when entering, till after a
## purchase, a clunk at the vending machine.

enum { BELL, TILL, CLUNK }

const PATHS: Array[String] = [SoundPaths.SHOP_BELL, SoundPaths.SHOP_TILL, SoundPaths.VENDING_CLUNK]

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
