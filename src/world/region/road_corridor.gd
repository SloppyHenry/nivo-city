class_name RoadCorridor
extends RefCounted
## Räumlicher Korridor der Regionsstraßen (W2.3): 64-m-Buckets mit Einträgen alle
## 4 m entlang jedes Weges. query(x, z) liefert Blend-Gewicht und Straßenhöhe:
## Gewicht 1 innerhalb halber Breite + 2 m Bankett, linear abnehmend über 12 m.
## Rein: keine Nodes; der TerrainMesher wendet ihn an.

const BUCKET := 64.0
const SHOULDER := 2.0
const BLEND := 12.0
## Abstand der Korridor-Einträge entlang des Weges; 2 m halten selbst bei 14 %
## Steigung die Abweichung vom Profil unter 0,3 m.
const SAMPLE := 2.0


## Ein Korridor-Eintrag an einer Stelle des Weges.
class Entry:
	extends RefCounted
	var x: float = 0.0
	var z: float = 0.0
	var half: float = 0.0
	var y: float = 0.0
	var bridge: bool = false


var _buckets: Dictionary = {}


## Baut den Korridor aus allen Profilen.
static func build(profiles: Array[RoadProfile]) -> RoadCorridor:
	var corridor := RoadCorridor.new()
	for profile: RoadProfile in profiles:
		corridor._add_path(profile)
	return corridor


## Abfrage bei (x, z): Dictionary mit weight (0 = keine Straße), y (Spiel-Y), bridge.
## Bei gleichem Gewicht gewinnt der nächste Eintrag.
func query(x: float, z: float) -> Dictionary:
	var best := {"weight": 0.0, "y": 0.0, "bridge": false, "dist": 1e9}
	var center := _bucket_of(x, z)
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			var entries: Array = _buckets.get(center + Vector2i(dx, dz), [])
			for entry: Entry in entries:
				var dist := Vector2(x, z).distance_to(Vector2(entry.x, entry.z))
				var w := clampf((BLEND - (dist - entry.half)) / BLEND, 0.0, 1.0)
				if w > best.weight or (w == best.weight and dist < best.dist):
					best = {"weight": w, "y": entry.y, "bridge": entry.bridge, "dist": dist}
	return best


## Gewicht an (x, z) allein (0..1).
func weight_at(x: float, z: float) -> float:
	return float(query(x, z).get("weight", 0.0))


## Bucket-Schlüssel eines Punktes.
static func _bucket_of(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / BUCKET)), int(floor(z / BUCKET)))


## Alle 4 m entlang des Weges einen Eintrag in die Buckets legen.
func _add_path(profile: RoadProfile) -> void:
	var path := profile.path
	var s := 0.0
	while s <= path.length() + 0.001:
		var p := path.point_at(s)
		var entry := Entry.new()
		entry.x = p.x
		entry.z = p.z
		entry.half = RoadPath.half_width(path.kind) + SHOULDER
		entry.y = profile.world_y_at(s)
		entry.bridge = profile.is_bridge_at(s)
		var key := _bucket_of(p.x, p.z)
		if not _buckets.has(key):
			_buckets[key] = []
		_buckets[key].append(entry)
		s += SAMPLE
