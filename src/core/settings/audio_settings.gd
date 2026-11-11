class_name AudioSettings
extends RefCounted
## Audio-Optionen (Sektion „audio"). Reine Daten, keine AudioServer-Aufrufe.

const SECTION: String = "audio"

const DEFAULT_MASTER: float = 0.8
const DEFAULT_MUSIC: float = 0.7
const DEFAULT_SFX: float = 0.8
const DEFAULT_AMBIENCE: float = 0.6
const DEFAULT_MUTE_UNFOCUSED: bool = true

var _master: float = DEFAULT_MASTER
var _music: float = DEFAULT_MUSIC
var _sfx: float = DEFAULT_SFX
var _ambience: float = DEFAULT_AMBIENCE
var _mute_unfocused: bool = DEFAULT_MUTE_UNFOCUSED


## Master-Lautstärke im Bereich 0.0 bis 1.0.
var master: float:
	get:
		return _master
	set(value):
		_master = clampf(value, 0.0, 1.0)


## Musiklautstärke im Bereich 0.0 bis 1.0.
var music: float:
	get:
		return _music
	set(value):
		_music = clampf(value, 0.0, 1.0)


## Lautstärke der Soundeffekte im Bereich 0.0 bis 1.0.
var sfx: float:
	get:
		return _sfx
	set(value):
		_sfx = clampf(value, 0.0, 1.0)


## Lautstärke der Umgebungsgeräusche im Bereich 0.0 bis 1.0.
var ambience: float:
	get:
		return _ambience
	set(value):
		_ambience = clampf(value, 0.0, 1.0)


## Ton stumm schalten, wenn das Fenster nicht aktiv ist.
var mute_unfocused: bool:
	get:
		return _mute_unfocused
	set(value):
		_mute_unfocused = value


## Schreibt alle Werte dieser Sektion in die ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "master", master)
	cfg.set_value(SECTION, "music", music)
	cfg.set_value(SECTION, "sfx", sfx)
	cfg.set_value(SECTION, "ambience", ambience)
	cfg.set_value(SECTION, "mute_unfocused", mute_unfocused)


## Liest die Werte. Fehlende oder falsch typisierte Werte ergeben den Default.
func read_from(cfg: ConfigFile) -> void:
	master = ConfigReader.read_float(cfg, SECTION, "master", DEFAULT_MASTER)
	music = ConfigReader.read_float(cfg, SECTION, "music", DEFAULT_MUSIC)
	sfx = ConfigReader.read_float(cfg, SECTION, "sfx", DEFAULT_SFX)
	ambience = ConfigReader.read_float(cfg, SECTION, "ambience", DEFAULT_AMBIENCE)
	mute_unfocused = ConfigReader.read_bool(cfg, SECTION, "mute_unfocused", DEFAULT_MUTE_UNFOCUSED)


## Setzt alle Werte auf Default.
func reset() -> void:
	master = DEFAULT_MASTER
	music = DEFAULT_MUSIC
	sfx = DEFAULT_SFX
	ambience = DEFAULT_AMBIENCE
	mute_unfocused = DEFAULT_MUTE_UNFOCUSED


## Liefert eine unabhängige Kopie.
func duplicate_settings() -> AudioSettings:
	var copy := AudioSettings.new()
	copy.master = master
	copy.music = music
	copy.sfx = sfx
	copy.ambience = ambience
	copy.mute_unfocused = mute_unfocused
	return copy
