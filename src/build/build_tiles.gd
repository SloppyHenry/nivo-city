class_name BuildTiles
extends RefCounted
## Build mode tile mapping: the world is split into 128 m tiles
## (far stage per tile, later rebuild per tile). Pure, no nodes.

## Edge length of a tile in m.
const SIZE := 128.0


## Tile (integer) for a world point in the xz plane.
static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / SIZE), floori(p.y / SIZE))


## Center of tile [t] in the xz plane.
static func center_of(t: Vector2i) -> Vector2:
	return (Vector2(t) + Vector2(0.5, 0.5)) * SIZE


## Assigns placements to their tiles: tile → Array[GlbPlacement].
static func group_placements(placements: Array[GlbPlacement]) -> Dictionary:
	var out := {}
	for p: GlbPlacement in placements:
		var o := p.transform.origin
		var t := tile_of(Vector2(o.x, o.z))
		if not out.has(t):
			out[t] = [] as Array[GlbPlacement]
		(out[t] as Array[GlbPlacement]).append(p)
	return out
