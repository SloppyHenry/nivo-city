extends RefCounted
## Reine Statistik über Frame-Zeiten in Mikrosekunden (T0.1): Sammeln,
## Durchschnitt, Perzentile und Ruckler-Zähler. Ohne Node, daher unit-testbar.
## Zugriff per preload (kein class_name, damit Treiber im -s-Modus kompilieren).

## Untere Grenze eines einfachen VSync-Frames (16,7 ms) in µs.
const VSYNC16_MIN_USEC := 15500
## Obere Grenze eines einfachen VSync-Frames (16,7 ms) in µs.
const VSYNC16_MAX_USEC := 17500
## Ruckler-Schwelle in µs (Frame länger als 25 ms).
const HITCH_USEC := 25000
## Harte Ruckler-Schwelle in µs (Frame länger als 50 ms).
const SPIKE_USEC := 50000

var _times: Array[int] = []


## Nimmt eine Frame-Zeit in Mikrosekunden auf.
func add(usec: int) -> void:
	_times.append(usec)


## Anzahl der aufgenommenen Frames.
func count() -> int:
	return _times.size()


## Durchschnittliche Frame-Zeit in µs; 0.0 bei leerer Liste.
func avg_usec() -> float:
	if _times.is_empty():
		return 0.0
	var sum := 0
	for t: int in _times:
		sum += t
	return float(sum) / _times.size()


## Perzentil [p] (0..100) der Frame-Zeiten in µs; Rangfolgeverfahren (nearest rank).
func percentile_usec(p: float) -> float:
	if _times.is_empty():
		return 0.0
	var sorted: Array[int] = _times.duplicate()
	sorted.sort()
	var rank := int(ceil(clampf(p, 0.0, 100.0) / 100.0 * sorted.size()))
	return float(sorted[clampi(rank - 1, 0, sorted.size() - 1)])


## Längste Frame-Zeit in µs; 0 bei leerer Liste.
func max_usec() -> int:
	if _times.is_empty():
		return 0
	var best := 0
	for t: int in _times:
		best = maxi(best, t)
	return best


## Anzahl der Frames über [limit] µs.
func over_usec(limit: int) -> int:
	var n := 0
	for t: int in _times:
		if t > limit:
			n += 1
	return n


## Anteil der Frames im einfachen VSync-Band (16,7 ms) in Prozent.
func vsync16_share() -> float:
	if _times.is_empty():
		return 0.0
	var n := 0
	for t: int in _times:
		if t >= VSYNC16_MIN_USEC and t <= VSYNC16_MAX_USEC:
			n += 1
	return 100.0 * n / _times.size()


## Alle Frame-Zeiten in Aufnahme-Reihenfolge (z. B. für die CSV-Datei).
func times() -> Array[int]:
	return _times.duplicate()
