extends RefCounted
## Fern-Mesh mit neuem Texturatlas: je ebener Teilfläche ein Rechteck, Farbe und Leuchten
## per Strahl vom Nah-Mesh abgetastet. Eine Surface, ein Material.

const Source := preload("res://tools/fern/fern_quelle.gd")

## Meter je Texel (wächst, bis der Atlas passt).
const FIRST_TEXEL := 0.25
const MAX_SIDE := 1024
const WIDTH := 512
## Strahlen je Texelkante. Gemittelt wird in sRGB (wie das Auge das Nah-Bild sieht), sonst
## leuchten feine Fensterraster als helle Bänder.
const SAMPLES := 3
## Start vor der Fläche und Reichweiten der beiden Versuche (m).
const AHEAD := 1.2
const REACH := [2.4, 8.0]

var _source: Source
## Teilflächen: {o, u, v, n, tris: PackedVector3Array, rect: Rect2i}.
var _parts: Array[Dictionary] = []


func _init(source: Source) -> void:
	_source = source


## Rechteck [param o] + [param u] + [param v] mit Normale [param n] (Hülle).
func add_quad(o: Vector3, u: Vector3, v: Vector3, n: Vector3) -> void:
	var tris := PackedVector3Array([o, o + u, o + u + v, o, o + u + v, o + v])
	# Godot: Vorderseite im Uhrzeigersinn, sonst dreht der Shader die Normale um.
	if u.cross(v).dot(n) > 0.0:
		tris = PackedVector3Array([o, o + u + v, o + u, o, o + v, o + u + v])
	_parts.append({"o": o, "u": u, "v": v, "n": n, "tris": tris})


## Vorhandenes Fern-Dreieck mit Normale [param n]; gleiche Ebene und Kante teilen ein Rechteck.
func add_triangles(faces: PackedVector3Array, normals: PackedVector3Array) -> void:
	var planes := {}
	for t: int in range(0, faces.size(), 3):
		var n := normals[t].snappedf(0.01).normalized()
		var key := [n.snappedf(0.01), snappedf(n.dot(faces[t]), 0.05)]
		if not planes.has(key):
			planes[key] = []
		_join(planes[key], faces.slice(t, t + 3))
	for key: Array in planes:
		for group: PackedVector3Array in planes[key]:
			_add_plane(group, key[0])


## Dreieck an eine Gruppe mit zwei gemeinsamen Ecken hängen, sonst neue Gruppe.
static func _join(groups: Array, tri: PackedVector3Array) -> void:
	for i: int in groups.size():
		var shared := 0
		for p: Vector3 in tri:
			shared += int((groups[i] as PackedVector3Array).has(p))
		if shared >= 2:
			var grown: PackedVector3Array = groups[i]
			grown.append_array(tri)
			groups[i] = grown
			return
	groups.append(tri)


func _add_plane(tris: PackedVector3Array, n: Vector3) -> void:
	var side := Vector3.UP.cross(n)
	side = Vector3.RIGHT if side.length() < 0.1 else side.normalized()
	var up := n.cross(side).normalized()
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for p: Vector3 in tris:
		var q := Vector2(p.dot(side), p.dot(up))
		lo = lo.min(q)
		hi = hi.max(q)
	var o := side * lo.x + up * lo.y + n * n.dot(tris[0])
	var size := (hi - lo).max(Vector2.ONE * 0.05)
	_parts.append({"o": o, "u": side * size.x, "v": up * size.y, "n": n, "tris": tris})


## Das fertige Mesh.
func build() -> ArrayMesh:
	var texel := FIRST_TEXEL
	var height := _pack(texel)
	while height > MAX_SIDE:
		texel *= 1.25
		height = _pack(texel)
	height = nearest_po2(height)
	var albedo := Image.create(WIDTH, height, false, Image.FORMAT_RGB8)
	var light := Image.create(WIDTH, height, false, Image.FORMAT_RGB8)
	for part: Dictionary in _parts:
		_bake(part, albedo, light)
	albedo.generate_mipmaps()
	light.generate_mipmaps()
	albedo.compress(Image.COMPRESS_BPTC)
	light.compress(Image.COMPRESS_BPTC)
	return _mesh(albedo, light)


## Rechtecke zeilenweise verteilen (höchste zuerst); liefert die Atlashöhe.
func _pack(texel: float) -> int:
	for part: Dictionary in _parts:
		var w := clampi(ceili((part["u"] as Vector3).length() / texel), 1, WIDTH)
		var h := maxi(1, ceili((part["v"] as Vector3).length() / texel))
		part["rect"] = Rect2i(0, 0, w, h)
	_parts.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (a["rect"] as Rect2i).size.y > (b["rect"] as Rect2i).size.y
	)
	var at := Vector2i.ZERO
	var row := 0
	for part: Dictionary in _parts:
		var r: Rect2i = part["rect"]
		if at.x + r.size.x > WIDTH:
			at = Vector2i(0, at.y + row)
			row = 0
		r.position = at
		part["rect"] = r
		at.x += r.size.x
		row = maxi(row, r.size.y)
	return at.y + row


func _bake(part: Dictionary, albedo: Image, light: Image) -> void:
	var r: Rect2i = part["rect"]
	var n: Vector3 = part["n"]
	var mean := [Color(0, 0, 0), Color(0, 0, 0), 0]
	var empty: Array[Vector2i] = []
	for y: int in r.size.y:
		for x: int in r.size.x:
			var found := _texel(part, Vector2(x, y), Vector2(r.size))
			var at := r.position + Vector2i(x, y)
			if found.is_empty():
				empty.append(at)
				continue
			mean = [mean[0] + found[0], mean[1] + found[1], mean[2] + 1]
			_put(albedo, light, at, found[0], found[1])
	var count := maxi(mean[2], 1)
	var fill: Color = mean[0] / count if mean[2] > 0 else _nearby(part["o"], n)
	for at: Vector2i in empty:
		_put(albedo, light, at, fill, mean[1] / count)


## [Farbe, Leuchten] des Texels als Mittel mehrerer Strahlen; leer ohne Treffer.
func _texel(part: Dictionary, cell: Vector2, size: Vector2) -> Array:
	var n: Vector3 = part["n"]
	var color := Color(0, 0, 0)
	var glow := Color(0, 0, 0)
	var hits := 0
	for reach: float in REACH:
		for i: int in SAMPLES:
			for j: int in SAMPLES:
				var uv := (cell + (Vector2(i, j) + Vector2.ONE * 0.5) / SAMPLES) / size
				var p: Vector3 = part["o"] + part["u"] * uv.x + part["v"] * uv.y
				var ahead := AHEAD if reach < 4.0 else reach * 0.5
				var found := _source.cast(p + n * ahead, -n, reach)
				if not found.is_empty():
					color += (found[0] as Color).linear_to_srgb()
					glow += _encode(found[1])
					hits += 1
		if hits > 0:
			return [color / hits, glow / hits]
	return []


## Farbe für eine Fläche ganz ohne Treffer: dunkle Wandfarbe.
func _nearby(_o: Vector3, _n: Vector3) -> Color:
	return NeonPalette.BUILDING_BASE[0]


## Leuchten (linear) als Texelwert: Anteil an der Fern-Stärke, sRGB.
static func _encode(glow: Color) -> Color:
	var k := 1.0 / FarMatch.MAX_ENERGY
	var e := Color(minf(glow.r * k, 1.0), minf(glow.g * k, 1.0), minf(glow.b * k, 1.0))
	return e.linear_to_srgb()


static func _put(albedo: Image, light: Image, at: Vector2i, color: Color, glow: Color) -> void:
	albedo.set_pixelv(at, Color(color.r, color.g, color.b))
	light.set_pixelv(at, Color(glow.r, glow.g, glow.b))


func _mesh(albedo: Image, light: Image) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var kinds := PackedVector2Array()
	var atlas := Vector2(albedo.get_size())
	var alpha := FarMatch.MAX_ENERGY / SurfaceMerger.ENERGY_SCALE
	for part: Dictionary in _parts:
		var r: Rect2i = part["rect"]
		var u: Vector3 = part["u"]
		var v: Vector3 = part["v"]
		for p: Vector3 in part["tris"]:
			var d: Vector3 = p - part["o"]
			var q := Vector2(d.dot(u) / u.length_squared(), d.dot(v) / v.length_squared())
			# Halber Texel Rand, damit nichts aus dem Nachbarrechteck blutet.
			var inner := Vector2(r.size) - Vector2.ONE * 0.1
			uvs.append((Vector2(r.position) + Vector2.ONE * 0.05 + q * inner) / atlas)
			verts.append(p)
			normals.append(part["n"])
			cols.append(Color(1.0, 1.0, 1.0, alpha))
			kinds.append(Vector2(FarMerger.KIND_TEXTURE, 0.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = kinds
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var facade := StandardMaterial3D.new()
	facade.albedo_texture = ImageTexture.create_from_image(albedo)
	facade.emission_texture = ImageTexture.create_from_image(light)
	mesh.surface_set_material(0, FarMerger.material(facade))
	return mesh
