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
	_add_darkened(roles, mi.mesh)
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


## Der Mix-Stil dunkelt Stoff nach (Blender `dunkler`, ganzzahlig je Kanal), ohne die
## Lichtrollen nachzutragen (Wunsch B102): fehlende Farben über diese Faktoren zuordnen.
const DARKEN: Array[float] = [0.68, 0.476, 0.7, 0.42, 0.78, 0.85, 0.75, 0.8, 0.6]


static func _add_darkened(roles: Dictionary, mesh: Mesh) -> void:
	for s: int in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		var n: String = mat.resource_name if mat else ""
		if roles.has(n) or not n.begins_with("vx_") or n.begins_with("vx_neon"):
			continue
		var hit: String = ""
		for f: float in DARKEN:
			hit = _darkened_role(roles, n, f)
			if hit != "":
				break
		if hit == "":
			hit = _uniform_role(roles, n)
		if hit != "":
			roles[n] = hit


static func _darkened_role(roles: Dictionary, name: String, f: float) -> String:
	for key: String in roles:
		if not key.begins_with("vx_") or key.begins_with("vx_neon"):
			continue
		var c: int = key.substr(3).hex_to_int()
		var d: int = (
			(int((c >> 16 & 255) * f) << 16) | (int((c >> 8 & 255) * f) << 8) | int((c & 255) * f)
		)
		if "vx_%06x" % d == name:
			return str(roles[key])
	return ""


## Letzter Versuch: gleichmäßig abgedunkelt (ein Faktor 0,3–0,95 für alle Kanäle, ±1).
static func _uniform_role(roles: Dictionary, name: String) -> String:
	var t: Color = Color(name.substr(3))
	for key: String in roles:
		if not key.begins_with("vx_") or key.begins_with("vx_neon"):
			continue
		var c: Color = Color(key.substr(3))
		var top: float = maxf(c.r, maxf(c.g, c.b))
		if top < 0.08:
			continue
		var f: float = maxf(t.r, maxf(t.g, t.b)) / top
		if f < 0.3 or f > 0.95:
			continue
		var ok := true
		for ch: int in 3:
			ok = ok and absf(t[ch] - c[ch] * f) <= 1.5 / 255.0
		if ok:
			return str(roles[key])
	return ""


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
	return "haar" if file.begins_with("kt_") else "unbekannt"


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
		if spec.has("fit"):
			_fit(arrays, d, base, spec["fit"])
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
	var bones: Array = spec["bones"]
	if (spec["roles"] as Array).has(role) and bones.is_empty():
		return idx
	var own: bool = (
		(spec.get("bone_roles", []) as Array).has(role) or (spec["roles"] as Array).has(role)
	)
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


## Kopfteile sind auf dem Standardkopf gebaut: um den Head-Knochen auf den Kopf des Monitors
## skalieren. [param fit] = [Kopfhöhe, Kopfbreite] in Metern (siehe [method head_size]).
func _fit(arrays: Array, d: Dictionary, base: Dictionary, fit: Array) -> void:
	var own: Vector2 = head_size(d)
	if own.x <= 0.0:
		return
	var k := Vector3(float(fit[1]) / own.y, float(fit[0]) / own.x, float(fit[0]) / own.x)
	var j: int = (base["bones"] as PackedStringArray).find("Head")
	var bind: Transform3D = (base["skin"] as Skin).get_bind_pose(j)
	var unbind: Transform3D = bind.affine_inverse()
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v: int in pos.size():
		pos[v] = unbind * ((bind * pos[v]) * k)
	arrays[Mesh.ARRAY_VERTEX] = pos


## Kopfhöhe und -breite aus den Blender-Reglern (`masse()`: Kopf = Größe × Kopfanteil,
## Breite = Kopf × 0,8 × Kopfbreite); Vector2.ZERO ohne Regler.
static func head_size(d: Dictionary) -> Vector2:
	var raw: Variant = JSON.parse_string(str((d["extras"] as Dictionary).get("regler", "")))
	if not raw is Dictionary:
		return Vector2.ZERO
	var r: Dictionary = raw
	var kopf: float = float(r.get("groesse_m", 0.0)) * float(r.get("kopf_anteil", 0.0))
	return Vector2(kopf, kopf * 0.8 * float(r.get("kopf_breite", 1.0)))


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
