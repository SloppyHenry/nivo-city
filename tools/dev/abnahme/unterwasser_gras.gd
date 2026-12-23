extends RefCounted
## Acceptance helper of unterwasser_test.gd.


## Grass blades standing in water (only reported: the greenery owns the grass field).
static func report(root: Node) -> void:
	for n: Node in root.find_children("GrassField", "MultiMeshInstance3D", true, false):
		var g := n as MultiMeshInstance3D
		var mm := g.multimesh
		var wet := 0
		var first := Vector3.ZERO
		for i: int in (
			mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		):
			var p := g.global_transform * mm.get_instance_transform(i).origin
			var w: WaterSample = WaterQuery.at(p)
			if w.wet() and p.y < w.level + 0.05:
				if wet == 0:
					first = p
				wet += 1
		print("UNTERWASSER GRAS im_wasser=%d von=%d erstes=%s" % [wet, mm.instance_count, first])
