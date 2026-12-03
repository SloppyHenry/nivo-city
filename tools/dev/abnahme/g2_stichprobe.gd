extends RefCounted
## G2.10 Stichprobe für Passprüfung und Bildtafel: gierige All-Pairs-Auswahl über Oberteil,
## Jacke, Hose, Schuhe, Frisur, Kopfbedeckung, Gehäuse und Größe (deterministisch).

const HEIGHTS: Array[float] = [0.85, 1.0, 1.15]


## Werte je Achse der Stichprobe.
static func axes() -> Dictionary:
	Avatar.ensure_shared()
	var cat: AvatarCatalog = Avatar.catalog
	return {
		"oberteil": cat.options("oberteil"),
		"jacke": cat.options("jacke"),
		"hose": cat.options("hose"),
		"schuhe": cat.options("schuhe"),
		"frisur": AvatarCatalog.FRISUREN.duplicate(),
		"kopfbedeckung": AvatarCatalog.KOPFBEDECKUNGEN.duplicate(),
		"kopf": AvatarCatalog.MONITORS.duplicate(),
		"groesse": HEIGHTS.map(func(h: float) -> String: return str(h)),
	}


## Gierige All-Pairs-Auswahl (deterministisch).
static func pairwise() -> Array[Dictionary]:
	var ax: Dictionary = axes()
	var keys: Array = ax.keys()
	var open := {}
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			for a: String in ax[keys[i]]:
				for b: String in ax[keys[j]]:
					open["%s=%s|%s=%s" % [keys[i], a, keys[j], b]] = true
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1210
	while not open.is_empty():
		var best: Dictionary = {}
		var best_n := -1
		for t: int in 40:
			var cand: Dictionary = _candidate(ax, keys, open, rng)
			var n: int = _covers(cand, keys, open, false)
			if n > best_n:
				best = cand
				best_n = n
		_covers(best, keys, open, true)
		out.append(best)
	return out


static func _candidate(
	ax: Dictionary, keys: Array, open: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	var first: String = open.keys()[rng.randi() % open.size()]
	var c := {}
	for part: String in first.split("|"):
		c[part.get_slice("=", 0)] = part.get_slice("=", 1)
	for k: String in keys:
		if not c.has(k):
			var vals: Array = ax[k]
			c[k] = vals[rng.randi() % vals.size()]
	return c


static func _covers(c: Dictionary, keys: Array, open: Dictionary, take: bool) -> int:
	var n := 0
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var key := "%s=%s|%s=%s" % [keys[i], c[keys[i]], keys[j], c[keys[j]]]
			if open.has(key):
				n += 1
				if take:
					open.erase(key)
	return n


## Konfiguration aus einer Stichproben-Zeile.
static func config_of(c: Dictionary) -> AvatarConfig:
	var cfg := AvatarConfig.new()
	for k: String in c:
		if k == "groesse":
			cfg.height = float(c[k])
		else:
			cfg.parts[k] = c[k]
	return cfg
