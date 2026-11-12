class_name LoopPlayer
extends AudioStreamPlayer
## Spielt eine WAV-Datei als nahtlose Endlosschleife auf einem Audio-Bus.
##
## Die Schleife sitzt auf einer Kopie der geladenen Ressource, damit der
## Ressourcen-Cache unverändert bleibt: mehrere Spieler derselben Datei würden
## sonst gegenseitig ihre Schleife überschreiben.

## Bytes pro Abtastwert bei 16-Bit-PCM.
const BYTES_PER_SAMPLE: int = 2

## Abtastwerte pro Sekunde, auf denen importierte Klangdaten abgespielt werden.
const MIX_RATE_HZ: float = 44100.0

## Die Format-Werte von [class AudioStreamWAV]. Godot 4.7 stellt diese Enum-Werte
## nicht als Konstanten bereit, deshalb sind sie hier Zahlen mit Namen.
const FORMAT_PCM_16: int = 1
const FORMAT_PCM_8: int = 2
const FORMAT_IMA_ADPCM: int = 3


## Lädt die Datei, schaltet die Schleife ein und startet die Wiedergabe.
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


## Beim Abbau die Wiedergabe beenden, damit der Abspieler und die Klangdaten
## nicht bis zum Programmende gehalten werden (Leak bei laufender Schleife).
func _exit_tree() -> void:
	stop()


## Anzahl der Abtastrahmen, unabhängig vom Import-Format des Klangdaten-Puffers.
static func frame_count(wav: AudioStreamWAV) -> int:
	var channels: int = 2 if wav.stereo else 1
	match wav.format:
		FORMAT_PCM_16:
			return wav.data.size() / (BYTES_PER_SAMPLE * channels)
		FORMAT_PCM_8:
			return wav.data.size() / channels
		_:
			# Komprimierte Formate (IMA_ADPCM) zählen die Rahmen über die Länge.
			return int(roundf(wav.get_length() * MIX_RATE_HZ))
