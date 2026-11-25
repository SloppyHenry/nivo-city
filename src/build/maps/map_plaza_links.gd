class_name MapPlazaLinks
extends RefCounted
## Plätze als Verbindung für die „Spielbereit?“-Prüfung (B7): Straßen, die an einem Platz
## enden, hängen über den Platz zusammen und sind keine Sackgassen.

## Zugabe in m um die Platzfläche (Straßenenden liegen auf dem Rand).
const MARGIN := 8.0


## Index des Platzes in [map], dessen Fläche (plus [constant MARGIN]) [p] enthält; sonst -1.
static func index_at(map: MapData, p: Vector2) -> int:
	for i: int in map.plazas.size():
		var pl: Dictionary = map.plazas[i]
		var d := p - Vector2(float(pl.get("x", 0.0)), float(pl.get("z", 0.0)))
		var rx := float(pl.get("rx", 0.0))
		var ry := float(pl.get("ry", 0.0))
		if str(pl.get("kind", "")) == "rund" or rx <= 0.0:
			rx = maxf(float(pl.get("radius", 0.0)), 1.0)
			ry = rx
		var local := d.rotated(-deg_to_rad(float(pl.get("angle_deg", 0.0))))
		var u := local.x / (rx + MARGIN)
		var v := local.y / (ry + MARGIN)
		if u * u + v * v <= 1.0:
			return i
	return -1
