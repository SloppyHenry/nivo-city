class_name BuildTiles
extends RefCounted
## Kachel-Zuordnung des Bau-Modus: die Welt ist in 128-m-Kacheln geteilt
## (Fernstufe je Kachel, später Neubau je Kachel). Rein, ohne Nodes.

## Kantenlänge einer Kachel in m.
const SIZE := 128.0


## Kachel (ganzzahlig) zu einem Weltpunkt in der xz-Ebene.
static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / SIZE), floori(p.y / SIZE))


## Mittelpunkt der Kachel [t] in der xz-Ebene.
static func center_of(t: Vector2i) -> Vector2:
	return (Vector2(t) + Vector2(0.5, 0.5)) * SIZE


## Ordnet Platzierungen ihren Kacheln zu: Kachel → Array[GlbPlacement].
static func group_placements(placements: Array[GlbPlacement]) -> Dictionary:
	var out := {}
	for p: GlbPlacement in placements:
		var o := p.transform.origin
		var t := tile_of(Vector2(o.x, o.z))
		if not out.has(t):
			out[t] = [] as Array[GlbPlacement]
		(out[t] as Array[GlbPlacement]).append(p)
	return out
