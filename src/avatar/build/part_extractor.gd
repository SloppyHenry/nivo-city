class_name PartExtractor
extends RefCounted
## Schneidet Teile (Flächen/Dreiecke) aus den Blender-Figuren und bindet sie
## auf das gemeinsame Grundskelett um. Starres Skinning: jeder Vertex hängt an genau einem Bone,
## also reicht v' = bind_basis⁻¹ · bind_spender · v.

const QUANT := 800.0

var _donors: Dictionary = {}
var _centroids: Dictionary = {}
var _parts: Dictionary = {}


## Spenderdaten: mesh, skin, rollen (Materialname → Rolle), bones (Bind-Index → Bonename).
func donor(file: String) -> Dictionary:
	if _donors.has(file):
		return _donors[file]
	var scene: PackedScene = load(AvatarCatalog.DIR + file + ".glb")
	var root: Node = scene.instantiate()
	var inner: Node = root.get_child(0)
	var skel: Skeleton3D = inner.get_node("Skeleton3D")
	var mi: MeshInstance3D = null
	for c: Node in skel.get_children():
		if c is MeshInstance3D and (c.name.ends_with("_koerper") or c.name.ends_with("_teil")):
			mi = c
	var extras: Dictionary = inner.get_meta("extras", {})
	var roles: Dictionary = JSON.parse_string(str(extras.get("lichtrollen", "{}")))
	var names: PackedStringArray = []
	for i: int in mi.skin.get_bind_count():
		var bn: String = mi.skin.get_bind_name(i)
		names.append(bn if bn != "" else skel.get_bone_name(mi.skin.get_bind_bone(i)))
	var d := {
		"file": file,
		"mesh": mi.mesh,
		"skin": mi.skin,
		"roles": roles,
		"bones": names,
		"transform": (inner as Node3D).transform,
		"extras": extras,
	}
	root.free()
	_donors[file] = d
	return d


## Das leere Skelett aus [param file]; der Aufrufer besitzt den Node.
static func new_skeleton(file: String) -> Skeleton3D:
	var root: Node = (load(AvatarCatalog.DIR + file + ".glb") as PackedScene).instantiate()
	var skel: Skeleton3D = root.get_child(0).get_node("Skeleton3D")
	skel.owner = null
	skel.get_parent().remove_child(skel)
	for c: Node in skel.get_children():
		skel.remove_child(c)
		c.free()
	root.free()
	return skel


## Rolle einer Fläche anhand des Materialnamens.
static func role_of(d: Dictionary, surface: int) -> String:
	var mat: Material = (d["mesh"] as Mesh).surface_get_material(surface)
	var n: String = mat.resource_name if mat else ""
	if n.begins_with("bildschirm_"):
		return "bildschirm"
	var roles: Dictionary = d.get("roles", {}) as Dictionary
	if roles.has(n):
		return str(roles[n])
	if n.contains("neon"):
		return "neon"
	var file: String = str(d.get("file", ""))
	if file.contains("_hut_"):
		return "kopfbedeckung"
	return "haar"


## Liefert das Teil als ArrayMesh, gebunden an [param base] (Spenderdaten des Grundkörpers).
func part(spec: Dictionary, base: Dictionary) -> ArrayMesh:
	var key: String = JSON.stringify(spec)
	if _parts.has(key):
		return _parts[key]
	var d: Dictionary = donor(str(spec["file"]))
	var ref: Dictionary = _centroid_set(str(spec["ref"])) if spec["ref"] != "" else {}
	var diff: Dictionary = _centroid_set(str(spec["diff"])) if spec["diff"] != "" else {}
	var remap: PackedInt32Array = _remap(d, base)
	var out := ArrayMesh.new()
	var mesh: ArrayMesh = d["mesh"]
	for s: int in mesh.get_surface_count():
		var role: String = role_of(d, s)
		var arrays: Array = mesh.surface_get_arrays(s)
		var keep: PackedInt32Array = _select(spec, role, arrays, d, ref, diff)
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		_rebind(arrays, d, base, remap)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surf: int = out.get_surface_count() - 1
		out.surface_set_material(surf, mesh.surface_get_material(s))
		out.surface_set_name(surf, str((spec.get("rename", {}) as Dictionary).get(role, role)))
	_parts[key] = out
	return out


func _select(
	spec: Dictionary, role: String, arrays: Array, d: Dictionary, ref: Dictionary, diff: Dictionary
) -> PackedInt32Array:
	var idx: PackedInt32Array = _indices(arrays)
	var keep := PackedInt32Array()
	if (spec["roles"] as Array).has(role):
		return idx
	var bones: Array = spec["bones"]
	var own: bool = (spec.get("bone_roles", []) as Array).has(role)
	var shared: bool = (own or AvatarCatalog.SHARED.has(role)) and not bones.is_empty()
	if not shared and diff.is_empty():
		return keep
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var stride: int = vb.size() / maxi(pos.size(), 1)
	var names: PackedStringArray = d["bones"]
	for t: int in range(0, idx.size(), 3):
		var c: Vector3i = _centroid(pos, idx, t)
		if shared:
			if not bones.has(names[vb[idx[t] * stride]]) or (ref.has(c) and not own):
				continue
		elif diff.has(c) or (not bones.is_empty() and not bones.has(names[vb[idx[t] * stride]])):
			continue
		keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	return keep


func _rebind(arrays: Array, d: Dictionary, base: Dictionary, remap: PackedInt32Array) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var stride: int = vb.size() / maxi(pos.size(), 1)
	var dskin: Skin = d["skin"]
	var bskin: Skin = base["skin"]
	for v: int in pos.size():
		var b: int = vb[v * stride]
		var j: int = remap[b]
		var xf: Transform3D = bskin.get_bind_pose(j).affine_inverse() * dskin.get_bind_pose(b)
		pos[v] = xf * pos[v]
		if not nor.is_empty():
			nor[v] = (xf.basis * nor[v]).normalized()
		for k: int in stride:
			vb[v * stride + k] = j if k == 0 else 0
	arrays[Mesh.ARRAY_VERTEX] = pos
	if not nor.is_empty():
		arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_BONES] = vb
	arrays[Mesh.ARRAY_TANGENT] = null


func _remap(d: Dictionary, base: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var bnames: PackedStringArray = base["bones"]
	for n: String in d["bones"] as PackedStringArray:
		out.append(maxi(bnames.find(n), 0))
	return out


func _centroid_set(file: String) -> Dictionary:
	if _centroids.has(file):
		return _centroids[file]
	var found := {}
	var mesh: ArrayMesh = donor(file)["mesh"]
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = _indices(arrays)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for t: int in range(0, idx.size(), 3):
			found[_centroid(pos, idx, t)] = true
	_centroids[file] = found
	return found


static func _centroid(pos: PackedVector3Array, idx: PackedInt32Array, t: int) -> Vector3i:
	var c: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) * (QUANT / 3.0)
	return Vector3i(roundi(c.x), roundi(c.y), roundi(c.z))


static func _indices(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] != null:
		return arrays[Mesh.ARRAY_INDEX]
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out := PackedInt32Array()
	out.resize(n)
	for i: int in n:
		out[i] = i
	return out
