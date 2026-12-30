class_name AudioSettings
extends RefCounted
## Audio options (section "audio"). Pure data, no AudioServer calls.

const SECTION: String = "audio"

const DEFAULT_MASTER: float = 0.8
const DEFAULT_MUSIC: float = 0.0
const DEFAULT_SFX: float = 0.8
const DEFAULT_AMBIENCE: float = 0.6
const DEFAULT_OTHER_CARS: float = 0.5
const DEFAULT_MUTE_UNFOCUSED: bool = true

var _master: float = DEFAULT_MASTER
var _music: float = DEFAULT_MUSIC
var _sfx: float = DEFAULT_SFX
var _ambience: float = DEFAULT_AMBIENCE
var _other_cars: float = DEFAULT_OTHER_CARS
var _mute_unfocused: bool = DEFAULT_MUTE_UNFOCUSED

## Master volume in the range 0.0 to 1.0.
var master: float:
	get:
		return _master
	set(value):
		_master = clampf(value, 0.0, 1.0)

## Music volume in the range 0.0 to 1.0.
var music: float:
	get:
		return _music
	set(value):
		_music = clampf(value, 0.0, 1.0)

## Sound effects volume in the range 0.0 to 1.0.
var sfx: float:
	get:
		return _sfx
	set(value):
		_sfx = clampf(value, 0.0, 1.0)

## Ambient sound volume in the range 0.0 to 1.0.
var ambience: float:
	get:
		return _ambience
	set(value):
		_ambience = clampf(value, 0.0, 1.0)

## Music from the tuned cars of other players ([CarStereo]), 0.0 (off) to 1.0.
var other_cars: float:
	get:
		return _other_cars
	set(value):
		_other_cars = clampf(value, 0.0, 1.0)

## Mute sound when the window is not active.
var mute_unfocused: bool:
	get:
		return _mute_unfocused
	set(value):
		_mute_unfocused = value


## Writes all values of this section to the ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "master", master)
	cfg.set_value(SECTION, "music", music)
	cfg.set_value(SECTION, "sfx", sfx)
	cfg.set_value(SECTION, "ambience", ambience)
	cfg.set_value(SECTION, "other_cars", other_cars)
	cfg.set_value(SECTION, "mute_unfocused", mute_unfocused)


## Reads the values. Missing or wrongly typed values give the default.
func read_from(cfg: ConfigFile) -> void:
	master = ConfigReader.read_float(cfg, SECTION, "master", DEFAULT_MASTER)
	music = ConfigReader.read_float(cfg, SECTION, "music", DEFAULT_MUSIC)
	sfx = ConfigReader.read_float(cfg, SECTION, "sfx", DEFAULT_SFX)
	ambience = ConfigReader.read_float(cfg, SECTION, "ambience", DEFAULT_AMBIENCE)
	other_cars = ConfigReader.read_float(cfg, SECTION, "other_cars", DEFAULT_OTHER_CARS)
	mute_unfocused = ConfigReader.read_bool(cfg, SECTION, "mute_unfocused", DEFAULT_MUTE_UNFOCUSED)


## Resets all values to default.
func reset() -> void:
	master = DEFAULT_MASTER
	music = DEFAULT_MUSIC
	sfx = DEFAULT_SFX
	ambience = DEFAULT_AMBIENCE
	other_cars = DEFAULT_OTHER_CARS
	mute_unfocused = DEFAULT_MUTE_UNFOCUSED


## Returns an independent copy.
func duplicate_settings() -> AudioSettings:
	var copy := AudioSettings.new()
	copy.master = master
	copy.music = music
	copy.sfx = sfx
	copy.ambience = ambience
	copy.other_cars = other_cars
	copy.mute_unfocused = mute_unfocused
	return copy
