class_name PetSounds
extends RefCounted
## Sounds of the pets by `laut` (`haustiere.json`), played in 3D like the dogs' barks.

const PATHS: Dictionary = {
	"bellen": "res://assets/audio/sfx/dog_bark_medium.wav",
	"miauen": "res://assets/audio/sfx/pet_meow.wav",
	"fiepen": "res://assets/audio/sfx/pet_mouse.wav",
	"iah": "res://assets/audio/sfx/pet_donkey.wav",
	"schnaufen": "res://assets/audio/sfx/pet_hedgehog.wav",
}
## Purring while being petted (cat only).
const PURR := "res://assets/audio/sfx/pet_purr.wav"
const VOLUME_DB: float = -12.0
const RANGE_M: float = 25.0


## A 3D player on the SFX bus for [param voice]; null without a sound.
static func player(voice: String) -> AudioStreamPlayer3D:
	return player_for(str(PATHS.get(voice, "")))


## A 3D player for the file [param path]; null if it is missing.
static func player_for(path: String) -> AudioStreamPlayer3D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path) as AudioStream
	p.volume_db = VOLUME_DB
	p.max_distance = RANGE_M
	p.bus = &"SFX"
	return p
