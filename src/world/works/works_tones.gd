class_name WorksTones
extends RefCounted
## Sounds of the machines in the works, made at the first use from tones that fit the loop
## exactly, so it has no seam. Made, not recorded: there is no licence to note.

const RATE := 22050
## Kind -> [length (s), tones as [Hz, strength], strength of the noise, its band (Hz), beats per
## second, level (dB)].
const KINDS: Dictionary[String, Array] = {
	"pumpe": [1.0, [[50, 0.5], [100, 0.3], [149, 0.15]], 0.18, [200, 700], 3, -14.0],
	"turbine":
	[1.0, [[50, 0.3], [100, 0.25], [400, 0.12], [801, 0.07]], 0.3, [300, 2400], 0, -10.0],
	"diesel": [1.0, [[25, 0.6], [50, 0.4], [75, 0.3], [125, 0.15]], 0.2, [80, 900], 12, -10.0],
	"luft": [1.0, [[60, 0.1]], 0.6, [150, 1200], 0, -18.0],
	"kran": [1.0, [[75, 0.3], [150, 0.3], [310, 0.2]], 0.12, [400, 1500], 0, -14.0],
	"windrad": [1.0, [[38, 0.12], [76, 0.08]], 0.7, [120, 900], 1, -12.0],
	"alarm": [1.0, [[660, 0.4], [990, 0.15]], 0.0, [], 2, -12.0],
}
## The rotor of a wind turbine is heard up to here (m).
const WIND_M := 220.0
const SIREN_S := 8.0
const GONG_S := 3.5
const GONG: Array[float] = [523.25, 659.25, 783.99]
const OTHER_DB: Dictionary[String, float] = {"sirene": -4.0, "gong": -8.0}
const NOISE_TONES := 60

static var _made: Dictionary[String, AudioStreamWAV] = {}


static func loudness(kind: String) -> float:
	return float(OTHER_DB[kind]) if OTHER_DB.has(kind) else float(KINDS[kind][5])


static func tone(kind: String) -> AudioStreamWAV:
	if not _made.has(kind):
		var samples := PackedFloat32Array()
		match kind:
			"sirene":
				samples = _siren()
			"gong":
				samples = _gong()
			_:
				samples = _hum(KINDS[kind])
		_made[kind] = _stream(samples, kind != "gong")
	return _made[kind]


static func _hum(shape: Array) -> PackedFloat32Array:
	var n := int(float(shape[0]) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var tones: Array = (shape[1] as Array).duplicate()
	var band: Array = shape[3]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for _i: int in NOISE_TONES if not band.is_empty() else 0:
		var strength := float(shape[2]) * 2.0 / sqrt(NOISE_TONES)
		tones.append([rng.randi_range(band[0], band[1]), strength])
	for t: Array in tones:
		var step := TAU * float(t[0]) / RATE
		var phase := rng.randf() * TAU
		for i: int in n:
			out[i] += sin(step * i + phase) * float(t[1])
	var beats := float(shape[4])
	for i: int in n if beats > 0.0 else 0:
		out[i] *= 0.65 + 0.35 * sin(TAU * beats * i / RATE)
	return out


## Swells up and down once per loop.
static func _siren() -> PackedFloat32Array:
	var n := int(SIREN_S * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i: int in n:
		var swell := 0.5 - 0.5 * cos(TAU * i / n)
		phase += TAU * lerpf(170.0, 430.0, swell) / RATE
		out[i] = (sin(phase) * 0.6 + sin(phase * 2.0) * 0.25) * (0.35 + 0.65 * swell)
	return out


static func _gong() -> PackedFloat32Array:
	var n := int(GONG_S * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k: int in GONG.size():
		var start := int(0.55 * k * RATE)
		for i: int in range(start, n):
			var t := float(i - start) / RATE
			out[i] += sin(TAU * GONG[k] * t) * exp(-t * 2.2) * minf(t * 200.0, 1.0) * 0.4
	return out


static func _stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	if loop:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_end = samples.size()
	return out
