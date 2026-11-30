extends RefCounted
## Nah-Mesh als Strahlenziel: je Dreieck die Farbe und Leuchtstärke, die der Nah-Shader zeigt.

var faces := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
## Leuchten je Dreieck (linear, Farbe × Stärke).
var glow := PackedColorArray()
var _rays: TriangleMesh
## Dreiecke mit Textur: Nummer -> [uv a, uv b, uv c, Farbbild, Leuchtbild, Grundleuchten,
## multiplizieren, Stärke].
var _textured := {}
var _images := {}


func _init(near: ArrayMesh) -> void:
	for i: int in near.get_surface_count():
		_add_surface(near.surface_get_arrays(i), near.surface_get_material(i))
	_rays = near.generate_triangle_mesh()


func _add_surface(a: Array, mat: Material) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var index: Variant = a[Mesh.ARRAY_INDEX]
	var idx := PackedInt32Array() if index == null else index as PackedInt32Array
	if idx.is_empty():
		idx = PackedInt32Array(range(verts.size()))
	var std := mat as StandardMaterial3D
	var painted: bool = a[Mesh.ARRAY_COLOR] != null
	if std != null:
		painted = painted and std.vertex_color_use_as_albedo
	for t: int in range(0, idx.size(), 3):
		var c := Color.MAGENTA
		var energy := 0.0
		if painted:
			c = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[idx[t]]
			if std == null:
				energy = c.a * SurfaceMerger.ENERGY_SCALE
		elif std != null:
			c = std.albedo_color.srgb_to_linear()
		var shine := c
		if std != null and std.emission_enabled:
			energy = std.emission_energy_multiplier
			shine = std.emission.srgb_to_linear()
		if std != null and std.albedo_texture != null:
			_note_texture(a, idx.slice(t, t + 3), std)
		for k: int in 3:
			faces.append(verts[idx[t + k]])
		colors.append(Color(c.r, c.g, c.b))
		glow.append(Color(shine.r * energy, shine.g * energy, shine.b * energy))


func _note_texture(a: Array, corners: PackedInt32Array, std: StandardMaterial3D) -> void:
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var shine: Texture2D = std.emission_texture if std.emission_enabled else null
	_textured[colors.size()] = [
		uv[corners[0]],
		uv[corners[1]],
		uv[corners[2]],
		_image(std.albedo_texture),
		null if shine == null else _image(shine),
		std.emission.srgb_to_linear(),
		std.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY,
		std.emission_energy_multiplier if std.emission_enabled else 0.0,
	]


func _image(tex: Texture2D) -> Image:
	if not _images.has(tex):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		_images[tex] = img
	return _images[tex]


## [Farbe, Leuchten] von Dreieck [param f] am Punkt [param at].
func sample(f: int, at: Vector3) -> Array:
	if not _textured.has(f):
		return [colors[f], glow[f]]
	var t: Array = _textured[f]
	var w := Geometry3D.get_triangle_barycentric_coords(
		at, faces[f * 3], faces[f * 3 + 1], faces[f * 3 + 2]
	)
	var uv: Vector2 = t[0] * w.x + t[1] * w.y + t[2] * w.z
	var color: Color = _pixel(t[3], uv) * colors[f]
	var shine: Color = t[5]
	if t[4] != null:
		var tex := _pixel(t[4], uv)
		shine = shine * tex if t[6] else shine + tex
	return [color, shine * float(t[7])]


static func _pixel(img: Image, uv: Vector2) -> Color:
	var size := img.get_size()
	var x := posmod(int(floorf(uv.x * size.x)), size.x)
	var y := posmod(int(floorf(uv.y * size.y)), size.y)
	return img.get_pixel(x, y).srgb_to_linear()


## Erster Treffer auf dem Weg von [param from] in Richtung [param dir] innerhalb
## [param reach]: [Farbe, Leuchten]; leer ohne Treffer.
func cast(from: Vector3, dir: Vector3, reach: float) -> Array:
	var hit := _rays.intersect_ray(from, dir)
	if hit.is_empty() or from.distance_to(hit["position"]) > reach:
		return []
	return sample(hit["face_index"], hit["position"])
