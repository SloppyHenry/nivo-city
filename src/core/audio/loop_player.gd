class_name LoopPlayer
extends AudioStreamPlayer
## Plays a WAV file as a seamless endless loop on an audio bus.
##
## The loop sits on a copy of the loaded resource so the
## resource cache stays unchanged: several players of the same file would
## otherwise overwrite each other's loop.

## Bytes per sample for 16-bit PCM.
const BYTES_PER_SAMPLE: int = 2

## The format values of [class AudioStreamWAV]. Godot 4.7 doesn't expose these enum values
## as constants, so they are named numbers here.
const FORMAT_PCM_8: int = 0
const FORMAT_PCM_16: int = 1
const FORMAT_IMA_ADPCM: int = 2
const FORMAT_QOA: int = 3


## Loads the file, turns on looping and starts playback.
func start_loop(path: String, p_bus: StringName, p_volume_db: float = 0.0) -> void:
	var loaded: AudioStreamWAV = load(path) as AudioStreamWAV
	if loaded == null:
		push_warning("Klangdatei fehlt: %s" % path)
		return
	var wav: AudioStreamWAV = loaded.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frame_count(wav)
	stream = wav
	bus = p_bus
	volume_db = p_volume_db
	play()


## Stops playback on teardown so the playback object and the sound data
## aren't held until the program ends (leak with a running loop).
func _exit_tree() -> void:
	stop()


## Number of sample frames, independent of the import format of the sound data buffer.
static func frame_count(wav: AudioStreamWAV) -> int:
	var channels: int = 2 if wav.stereo else 1
	match wav.format:
		FORMAT_PCM_16:
			return wav.data.size() / (BYTES_PER_SAMPLE * channels)
		FORMAT_PCM_8:
			return wav.data.size() / channels
		_:
			# Compressed formats (IMA_ADPCM, QOA) count frames via the length, at the file's own
			# rate: a loop end behind the last frame ends the playback instead of looping.
			return roundi(wav.get_length() * wav.mix_rate)
