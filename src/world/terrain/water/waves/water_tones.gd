class_name WaterTones
extends RefCounted
## Short water sounds made from noise at the first use, kept for the whole run: band-limited
## noise with a fast rise and a slow fall, some with rising bubble blips. Made, not recorded,
## so there is no licence to note.

enum Kind { SPLASH, PLUNGE, SURFACE, WADE, STROKE, WASH, BOOM, GURGLE }

const RATE := 22050
## Per kind: length s, low-pass 0..1 (higher = brighter), rise s, bubbles per second,
## and for some a deep thump (share) and the gain of the noise.
const SHAPE := {
	Kind.SPLASH: [0.55, 0.55, 0.006, 6.0],
	Kind.PLUNGE: [0.8, 0.2, 0.012, 14.0],
	Kind.SURFACE: [0.4, 0.4, 0.02, 4.0],
	Kind.WADE: [0.28, 0.3, 0.03, 0.0],
	Kind.STROKE: [0.36, 0.38, 0.05, 2.0],
	Kind.WASH: [0.9, 0.16, 0.15, 3.0],
	Kind.BOOM: [1.5, 0.13, 0.008, 16.0, 0.75, 3.0],
	Kind.GURGLE: [1.3, 0.05, 0.25, 26.0, 0.0, 3.0],
}

static var _made := {}


static func get_tone(kind: int) -> AudioStreamWAV:
	if not _made.has(kind):
		_made[kind] = make(kind)
	return _made[kind]


## Builds the sound [param kind] (16-bit mono).
static func make(kind: int, seed_value := 7) -> AudioStreamWAV:
	var s: Array = SHAPE[kind]
	var n := int(float(s[0]) * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + kind
	var data := PackedByteArray()
	data.resize(n * 2)
	var thump := float(s[4]) if s.size() > 4 else 0.0
	var gain := float(s[5]) if s.size() > 5 else 1.6
	var low := 0.0
	var low2 := 0.0
	var bubble := 0.0
	var freq := 0.0
	for i: int in n:
		var t := float(i) / RATE
		var env := minf(t / float(s[2]), 1.0) * exp(-t * 6.0 / float(s[0]))
		low += (rng.randf_range(-1.0, 1.0) - low) * float(s[1])
		low2 += (low - low2) * float(s[1])
		if rng.randf() < float(s[3]) / RATE:
			bubble = 1.0
			freq = rng.randf_range(400.0, 1100.0)
		bubble *= 0.9993
		freq *= 1.00008
		var blip := sin(TAU * freq * t) * bubble * bubble * 0.35
		# The thump falls from 75 to 40 Hz and is gone after a third of a second.
		var deep := sin(TAU * (40.0 * t + 2.5 * (1.0 - exp(-t * 14.0)))) * exp(-t * 9.0) * thump
		var v := clampf((low2 * gain + blip) * env + deep, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
