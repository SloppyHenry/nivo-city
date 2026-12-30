class_name SoundPaths
extends RefCounted
## Paths and levels of all sound files in one place.

const MUSIC: String = "res://assets/audio/music/chill_lofi.wav"
## Guitar pieces of the buskers.
const BUSKER: Array[String] = [
	"res://assets/audio/music/busker_cold_and_damp.ogg",
	"res://assets/audio/music/busker_comfy_cozy.ogg",
	"res://assets/audio/music/busker_east_coast_autumn.ogg",
	"res://assets/audio/music/busker_november_lullaby.ogg",
]
const AMBIENCE: String = "res://assets/audio/sfx/ambience_city.wav"
const ENGINE: String = "res://assets/audio/sfx/engine_loop.wav"
const HORN: String = "res://assets/audio/sfx/horn.wav"
## Two-tone siren of ambulance and police (synthetic, tools/gen_siren_audio.py).
const SIREN: String = "res://assets/audio/sfx/siren_loop.wav"
## Dog barks by size class: small, medium, large.
const DOG_BARKS: Array[String] = [
	"res://assets/audio/sfx/dog_bark_small.wav",
	"res://assets/audio/sfx/dog_bark_medium.wav",
	"res://assets/audio/sfx/dog_bark_large.wav",
]
const RAIN: String = "res://assets/audio/sfx/rain_loop.wav"
const WIND: String = "res://assets/audio/sfx/wind_loop.wav"
## Building blocks of thunder ([ThunderMixer]): folder and number of files per kind.
const THUNDER_DIR: String = "res://assets/audio/sfx/thunder/"
const THUNDER_BLOCKS: Dictionary[String, int] = {"knall": 5, "grollen": 9, "nachhall": 4}
const UI_CLICK: String = "res://assets/audio/sfx/ui_click.wav"
const UI_HOVER: String = "res://assets/audio/sfx/ui_hover.wav"
## Footsteps: kind (FootSurface) and variant 0..4.
const STEPS: String = "res://assets/audio/sfx/steps/%s_%d.wav"
const BUILD_PLACE: String = "res://assets/audio/sfx/build_place.wav"
const BUILD_DEMOLISH: String = "res://assets/audio/sfx/build_demolish.wav"

## Pegel in dB.
const MUSIC_DB: float = -6.0
const AMBIENCE_DB: float = -12.0
## Loops of the districts on top of the quiet city loop, a little below it: up to three of them
## play at once.
const AMB_LAYER_DB: float = -16.5
## Weather at full strength (rain, wind, thunder).
const RAIN_DB: float = -10.0
const WIND_DB: float = -14.0
const THUNDER_DB: float = -1.0
const ENGINE_DB: float = -10.0
const BUILD_DB: float = -10.0
const STEP_DB: float = -14.0

## Ambience per district ([DistrictAmbience]): loops and rare single sounds.
const AMB_TRAFFIC: String = "res://assets/audio/sfx/ambience/traffic.wav"
const AMB_CROWD: String = "res://assets/audio/sfx/ambience/crowd.wav"
const AMB_RESIDENTIAL: String = "res://assets/audio/sfx/ambience/residential.wav"
const AMB_INDUSTRY: String = "res://assets/audio/sfx/ambience/industry.wav"
const AMB_CRICKETS: String = "res://assets/audio/sfx/ambience/crickets.wav"
const AMB_BIRDS: String = "res://assets/audio/sfx/ambience/birds.wav"
const AMB_WATER: String = "res://assets/audio/sfx/ambience/water.wav"
const AMB_TRAIN: String = "res://assets/audio/sfx/ambience/train_far.wav"
const AMB_SHIP_HORN: String = "res://assets/audio/sfx/ambience/ship_horn_far.wav"
const AMB_OWL: String = "res://assets/audio/sfx/ambience/owl.wav"
## Single sounds of the district ambience, at full level (far away, under the loops).
const AMB_EVENT_DB: float = -18.0

## Shops: door chime, till, vending machine (synthetic, tools/gen_shop_audio.py).
const SHOP_BELL: String = "res://assets/audio/sfx/shop_bell.wav"
const SHOP_TILL: String = "res://assets/audio/sfx/shop_till.wav"
const VENDING_CLUNK: String = "res://assets/audio/sfx/vending_clunk.wav"
const SHOP_DB: float = -12.0
