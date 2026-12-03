class_name B0Hlod
extends RefCounted
## B0-Spike, Messung 3: Fernstufe als Prototyp. Alle Gebäude einer Kachel werden
## zu einem Quader-Mesh (ein Draw Call, ein Material, Vertexfarbe) verschmolzen.
## Nur für das Mess-Skript; nicht im Spiel eingeschaltet.

const TILE := 128.0


## Baut je Kachel einen MeshInstance3D aus den Hüllquadern (AABB des Fern-Meshes) aller [placements].
static func build(placements: Array[GlbPlacement]) -> Node3D:
	var root := Node3D.new()
	root.name = "B0Hlod"
	var tiles := {}
	var boxes := {}
	for p: GlbPlacement in placements:
		var key := "%s/%s" % [p.group, p.model]
		if not boxes.has(key):
			boxes[key] = BuildingAssets.far_mesh(key).get_aabb()
		var o := p.transform.origin
		var t := Vector2i(floori(o.x / TILE), floori(o.z / TILE))
		if not tiles.has(t):
			tiles[t] = PackedVector3Array()
		var list: PackedVector3Array = tiles[t]
		var box: AABB = boxes[key]
		# Merkt Transform-Spalten und Box je Eintrag als 4 Vektoren (Mitte, Größe, x-Achse, z-Achse).
		var b := p.transform.basis
		list.append_array([p.transform * box.get_center(), box.size, b.x, b.z])
		tiles[t] = list
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for t: Vector2i in tiles:
		var inst := MeshInstance3D.new()
		inst.mesh = _tile_mesh(tiles[t])
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)
	return root


static func _tile_mesh(list: PackedVector3Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i: int in range(0, list.size(), 4):
		var tint: Color = NeonPalette.BUILDING_BASE[(i / 4) % NeonPalette.BUILDING_BASE.size()]
		_add_box(verts, norms, cols, idx, list[i], list[i + 1], list[i + 2], list[i + 3], tint)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Ein Quader (24 Ecken, 12 Dreiecke) um [center], ausgerichtet an [ax] (x) und [az] (z).
static func _add_box(
	v: PackedVector3Array,
	n: PackedVector3Array,
	c: PackedColorArray,
	idx: PackedInt32Array,
	center: Vector3,
	size: Vector3,
	ax: Vector3,
	az: Vector3,
	tint: Color
) -> void:
	var basis := Basis(ax, Vector3.UP, az)
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
		[Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
		[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]
	for f: Array in faces:
		var nrm: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var base := v.size()
		var mid := center + basis * (nrm * h)
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(mid + basis * (u * h * s.x + w * h * s.y))
			n.append(basis * nrm)
			c.append(tint)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
