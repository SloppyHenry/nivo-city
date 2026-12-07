class_name LoadTimeline
extends RefCounted
## Turns the fixed step fractions of the loaders into fractions of the real time.
##
## Every load records when which nominal fraction was reached; the next load maps the
## nominal values through this curve, so the bar moves evenly instead of jumping to 60 %
## in one second and then crawling. Without a record the measured default applies.

const PATH := "user://load_timeline.cfg"
## Smallest rise of the nominal fraction that gets its own point.
const MIN_STEP := 0.01
## Measured on a first start (nominal fraction → time fraction).
const DEFAULT: PackedFloat32Array = [
	0.0,
	0.0,
	0.08,
	0.04,
	0.25,
	0.07,
	0.55,
	0.10,
	0.62,
	0.11,
	0.65,
	0.22,
	0.84,
	0.80,
	0.86,
	0.90,
	0.96,
	0.97,
	1.0,
	1.0
]

## Typical duration of a full load (ms), measured.
const DEFAULT_TOTAL_MS := 9500.0

## Pairs (nominal, time fraction), ascending in both.
var curve: PackedFloat32Array = DEFAULT
var total_ms := DEFAULT_TOTAL_MS
var _marks: PackedFloat32Array = []
var _t0 := Time.get_ticks_msec()


static func load_saved() -> LoadTimeline:
	var t := LoadTimeline.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		var c: Variant = cfg.get_value("load", "curve", PackedFloat32Array())
		if c is PackedFloat32Array and is_valid(c as PackedFloat32Array):
			t.curve = c as PackedFloat32Array
			t.total_ms = maxf(float(cfg.get_value("load", "total_ms", DEFAULT_TOTAL_MS)), 1000.0)
	return t


## Expected bar position: by elapsed time inside the current step, never past its end.
## Long steps that report no progress of their own keep moving this way.
func expected(nominal: float) -> float:
	var base := to_time(nominal)
	var cap := base
	for i: int in range(0, curve.size(), 2):
		if curve[i] > nominal + MIN_STEP * 0.5:
			cap = curve[i + 1]
			break
	var by_time := float(Time.get_ticks_msec() - _t0) / total_ms
	return clampf(by_time, base, maxf(base, cap - 0.01))


## Maps a nominal fraction to the expected time fraction.
func to_time(nominal: float) -> float:
	var v := clampf(nominal, 0.0, 1.0)
	for i: int in range(2, curve.size(), 2):
		var n0 := curve[i - 2]
		var n1 := curve[i]
		if v <= n1:
			var part := 0.0 if n1 <= n0 else (v - n0) / (n1 - n0)
			return lerpf(curve[i - 1], curve[i + 1], part)
	return 1.0


## Records that [param nominal] was reached now (ascending values only).
func mark(nominal: float) -> void:
	# Packed floats are 32 bit: compare with a margin, and keep the curve short.
	if not _marks.is_empty() and nominal < _marks[_marks.size() - 2] + MIN_STEP:
		return
	_marks.append(nominal)
	_marks.append(float(Time.get_ticks_msec() - _t0))


## Saves the measured curve of this load for the next one.
func save() -> void:
	var c := measured()
	if not is_valid(c):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("load", "curve", c)
	cfg.set_value("load", "total_ms", _marks[_marks.size() - 1])
	cfg.save(PATH)


## Curve of this load normalized to 0..1 in time.
func measured() -> PackedFloat32Array:
	if _marks.size() < 4:
		return PackedFloat32Array()
	var total := maxf(_marks[_marks.size() - 1], 1.0)
	var out := PackedFloat32Array([0.0, 0.0])
	for i: int in range(0, _marks.size(), 2):
		if _marks[i] > 0.0:
			out.append(_marks[i])
			out.append(_marks[i + 1] / total)
	if out[out.size() - 2] < 1.0:
		out.append(1.0)
		out.append(1.0)
	out[out.size() - 1] = 1.0  # the end is always the full time
	return out


static func is_valid(c: PackedFloat32Array) -> bool:
	if c.size() < 4 or c.size() % 2 != 0:
		return false
	for i: int in range(2, c.size(), 2):
		if c[i] < c[i - 2] or c[i + 1] < c[i - 1]:
			return false
	return is_equal_approx(c[c.size() - 2], 1.0) and is_equal_approx(c[c.size() - 1], 1.0)
