class_name MapPlazaLinks
extends RefCounted
## Squares as connections for the "Ready to play?" check: streets that end at a square
## are connected through it and are not dead ends.

## Margin in m around the square area (street ends lie on its edge).
const MARGIN := 8.0


## Index of the square in [map] whose area (plus [constant MARGIN]) contains [p]; otherwise -1.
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
