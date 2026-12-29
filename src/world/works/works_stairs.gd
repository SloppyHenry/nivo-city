class_name WorksStairs
extends RefCounted
## Stairs and walkways of the works that are open to the air: the scaffolds and galleries of the
## shelter over the ruined reactor. They stand in the list of the works (`stege`) as
## [code][x, z, width, depth, height at the smaller z, height at the larger z][/code] in the model.


static func raise(placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		var layout: Dictionary = WorksState.layouts().get(WorksState.key_of(p), {})
		for d: Array in layout.get("stege", []):
			WalkDecks.add(p.transform, Rect2(d[0], d[1], d[2], d[3]), d[4], d[5])
