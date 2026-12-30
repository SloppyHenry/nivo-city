class_name SnowCapCover
extends RefCounted
## Puts [SnowCaps] on whole scene parts: model instances (bridge parts, tunnel
## portals) and MultiMesh batches (street furniture, lamp poles). Each cap
## hangs under the node it covers.


## Light snow on every MultiMesh under [param root] (street furniture, lamp
## poles): per MultiMesh a cap MultiMesh with the same instances as a child.
static func cover_multimesh(root: Node, mode := SnowCaps.PROP) -> void:
	for n: Node in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		SnowCaps.request(
			mmi.multimesh.mesh,
			func(caps: ArrayMesh) -> void:
				if caps == null or not is_instance_valid(mmi):
					return
				var src := mmi.multimesh
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = caps
				mm.instance_count = src.instance_count
				for i: int in src.instance_count:
					mm.set_instance_transform(i, src.get_instance_transform(i))
				var cap := MultiMeshInstance3D.new()
				cap.name = "Schnee"
				cap.multimesh = mm
				cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cap.visibility_range_end = mmi.visibility_range_end
				mmi.add_child(cap)
				SnowCapSwitch.add(cap),
			mode,
			mmi
		)


## Snow caps on every visible model mesh under [param root] (scene instances
## such as bridge parts and tunnel portals); each cap hangs under its mesh.
static func cover_scene(root: Node3D) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or String(mi.name).ends_with("_fern") or not mi.is_visible_in_tree():
			continue
		SnowCaps.request(
			mi.mesh,
			func(caps: ArrayMesh) -> void:
				if caps != null and is_instance_valid(mi):
					var cap := MeshInstance3D.new()
					cap.name = "Schnee"
					cap.mesh = caps
					mi.add_child(cap)
					SnowCapSwitch.add(cap),
			SnowCaps.BUILDING,
			mi
		)
