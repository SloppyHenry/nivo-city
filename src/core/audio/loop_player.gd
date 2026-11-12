class_name LoopPlayer
extends AudioStreamPlayer
## Spielt eine WAV-Datei als nahtlose Endlosschleife auf einem Audio-Bus.

## Bytes pro Abtastwert (16 Bit).
const BYTES_PER_SAMPLE: int = 2


## Lädt die Datei, schaltet die Schleife ein und startet die Wiedergabe.
func start_loop(path: String, p_bus: StringName, p_volume_db: float = 0.0) -> void:
	var wav: AudioStreamWAV = load(path) as AudioStreamWAV
	if wav == null:
		push_warning("Klangdatei fehlt: %s" % path)
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frame_count(wav)
	stream = wav
	bus = p_bus
	volume_db = p_volume_db
	play()


## Anzahl der Abtastrahmen eines 16-Bit-WAV.
static func frame_count(wav: AudioStreamWAV) -> int:
	var channels: int = 2 if wav.stereo else 1
	return wav.data.size() / (BYTES_PER_SAMPLE * channels)
