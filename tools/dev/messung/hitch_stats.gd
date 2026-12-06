extends RefCounted
## Pure statistics over frame times in microseconds: collecting,
## average, percentiles and hitch counters. Without a Node, hence unit-testable.
## Access via preload (no class_name, so drivers compile in -s mode).

## Lower bound of a simple VSync frame (16.7 ms) in µs.
const VSYNC16_MIN_USEC := 15500
## Upper bound of a simple VSync frame (16.7 ms) in µs.
const VSYNC16_MAX_USEC := 17500
## Hitch threshold in µs (frame longer than 25 ms).
const HITCH_USEC := 25000
## Hard hitch threshold in µs (frame longer than 50 ms).
const SPIKE_USEC := 50000

var _times: Array[int] = []


## Records a frame time in microseconds.
func add(usec: int) -> void:
	_times.append(usec)


## Number of recorded frames.
func count() -> int:
	return _times.size()


## Average frame time in µs; 0.0 for an empty list.
func avg_usec() -> float:
	if _times.is_empty():
		return 0.0
	var sum := 0
	for t: int in _times:
		sum += t
	return float(sum) / _times.size()


## Percentile [p] (0..100) of the frame times in µs; nearest-rank method.
func percentile_usec(p: float) -> float:
	if _times.is_empty():
		return 0.0
	var sorted: Array[int] = _times.duplicate()
	sorted.sort()
	var rank := int(ceil(clampf(p, 0.0, 100.0) / 100.0 * sorted.size()))
	return float(sorted[clampi(rank - 1, 0, sorted.size() - 1)])


## Longest frame time in µs; 0 for an empty list.
func max_usec() -> int:
	if _times.is_empty():
		return 0
	var best := 0
	for t: int in _times:
		best = maxi(best, t)
	return best


## Number of frames over [limit] µs.
func over_usec(limit: int) -> int:
	var n := 0
	for t: int in _times:
		if t > limit:
			n += 1
	return n


## Share of frames in the simple VSync band (16.7 ms) in percent.
func vsync16_share() -> float:
	if _times.is_empty():
		return 0.0
	var n := 0
	for t: int in _times:
		if t >= VSYNC16_MIN_USEC and t <= VSYNC16_MAX_USEC:
			n += 1
	return 100.0 * n / _times.size()


## All frame times in recording order (e.g. for the CSV file).
func times() -> Array[int]:
	return _times.duplicate()
