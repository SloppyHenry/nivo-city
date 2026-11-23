class_name FarTiles
extends Node3D
## Fernstufe der Gebäude (HLOD): je 128-m-Kachel ein Mesh aus den Hüllquadern aller Häuser,
## ein Material mit Fensterlicht aus [NeonPalette]. Nur sichtbar in der Bau-Fernstufe.

const SHADER := preload("res://src/build/far_window.gdshader")

var tile_count := 0
var building_count := 0

var _mat: ShaderMaterial


## Baut je Kachel ein Mesh aus [placements]. Liefert die Zahl der Kacheln.
func build(placements: Array[GlbPlacement]) -> int:
	for c: Node in get_children():
		c.queue_free()
	var mat := ShaderMaterial.new()
	_mat = mat
	mat.shader = SHADER
	mat.set_shader_parameter("window_warm", NeonPalette.WINDOW_WARM)
	mat.set_shader_parameter("window_cool", NeonPalette.WINDOW_COOL)
	mat.set_shader_parameter("accent_a", NeonPalette.NEON_PINK)
	mat.set_shader_parameter("accent_b", NeonPalette.NEON_CYAN)
	mat.set_shader_parameter("accent_c", NeonPalette.NEON_VIOLET)
	var boxes := {}
	var groups := BuildTiles.group_placements(placements)
	for t: Vector2i in groups:
		var inst := MeshInstance3D.new()
		inst.name = "Kachel_%d_%d" % [t.x, t.y]
		inst.mesh = _tile_mesh(groups[t], boxes)
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	tile_count = groups.size()
	building_count = placements.size()
	return tile_count


## Ersetzt das Mesh der Kachel [t] durch die Häuser [list] (Bau-Modus, nach einer Änderung).
func rebuild_tile(t: Vector2i, list: Array[GlbPlacement]) -> void:
	var node := get_node_or_null("Kachel_%d_%d" % [t.x, t.y]) as MeshInstance3D
	if list.is_empty():
		if node != null:
			remove_child(node)
			node.free()
		return
	if node == null:
		node = MeshInstance3D.new()
		node.name = "Kachel_%d_%d" % [t.x, t.y]
		node.material_override = _mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	node.mesh = _tile_mesh(list, {})


static func _tile_mesh(list: Array[GlbPlacement], boxes: Dictionary) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i: int in list.size():
		var p := list[i]
		var key := "%s/%s" % [p.group, p.model]
		if not boxes.has(key):
			boxes[key] = BuildingAssets.far_mesh(key).get_aabb()
		var box: AABB = boxes[key]
		var tint: Color = NeonPalette.BUILDING_BASE[i % NeonPalette.BUILDING_BASE.size()].darkened(
			0.4
		)
		var b := p.transform.basis
		var mid := p.transform * box.get_center()
		var accent := fposmod(
			absf(p.transform.origin.x * 0.137 + p.transform.origin.z * 0.291), 1.0
		)
		_add_box(
			v,
			n,
			c,
			uv,
			idx,
			mid,
			box.size,
			b.x,
			b.z,
			tint,
			Vector2(mid.y + box.size.y * 0.5, accent)
		)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


const _FACES: Array = [
	[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
	[Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
	[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
	[Vector3.BACK, Vector3.UP, Vector3.LEFT],
	[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
]


## Quader (ohne Boden) um [center], ausgerichtet an [ax] (x) und [az] (z).
static func _add_box(
	v: PackedVector3Array,
	n: PackedVector3Array,
	c: PackedColorArray,
	uvs: PackedVector2Array,
	idx: PackedInt32Array,
	center: Vector3,
	size: Vector3,
	ax: Vector3,
	az: Vector3,
	tint: Color,
	extra: Vector2
) -> void:
	var basis := Basis(ax, Vector3.UP, az)
	var h := size * 0.5
	for f: Array in _FACES:
		var nrm: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var base := v.size()
		var mid := center + basis * (nrm * h)
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(mid + basis * (u * h * s.x + w * h * s.y))
			n.append(basis * nrm)
			c.append(tint)
			uvs.append(extra)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
