class_name FarStreets
extends Node3D
## Fernstufe der Straßen (je 128-m-Kachel ein Mesh): Asphalt in voller Breite, leuchtende
## Kanten und Mittellinie in [NeonPalette]-Farben. Gleise und Wege leuchten in eigener Farbe.

const SHADER := preload("res://src/build/far_streets.gdshader")
## Höhe über dem Boden in m (über Fahrbahn und Gehweg des Spiels).
const LIFT := 0.35
## Breite der leuchtenden Kante und Mittellinie in m.
## Zusätzliche Höhe über dem Gelände in m (Dämme und Einschnitte der Straßen).
const TERRAIN_AIR := 2.5
const EDGE := 1.6
const CENTER := 0.9
## Ab dieser Fahrbahnbreite (m) gibt es Kantenlinien und Mittellinie.
const MIN_LINES := 8.0

## Gelände, auf dem die Straßen liegen (null = flach); gibt ein Stück Luft gegen Böschungen.
var ground: GroundHeight
var tile_count := 0
var triangle_count := 0
## Nur diese Kacheln bauen (leer = alle).
var _only := {}
var _line := PackedVector2Array()
var _nrm := PackedVector2Array()


## Baut die Kachel-Meshes aus den Segmenten von [map]; liefert die Zahl der Kacheln.
func build(map: MapData) -> int:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var idx := MapGeometry.node_index(map)
	var tiles := {}
	for seg: Dictionary in map.segments:
		var line := MapGeometry.polyline(seg, idx)
		if line.size() >= 2:
			_add_segment(tiles, line, seg)
	for t: Vector2i in tiles:
		var arrays: Array = tiles[t]
		var inst := MeshInstance3D.new()
		inst.name = "Strasse_%d_%d" % [t.x, t.y]
		inst.mesh = _mesh(arrays)
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	tile_count = tiles.size()
	return tile_count


## Farben (Fahrbahn, Linie) je Art des Segments.
static func colors_of(seg: Dictionary) -> Array[Color]:
	match str(seg.get("kind", "")):
		"gleis":
			return [NeonPalette.ASPHALT.lightened(0.1), NeonPalette.NEON_ORANGE]
		"parkweg":
			return [NeonPalette.ASPHALT.lightened(0.18), NeonPalette.NEON_GREEN.darkened(0.3)]
		"bruecke":
			return [NeonPalette.ASPHALT.lightened(0.2), NeonPalette.NEON_CYAN]
	return [NeonPalette.ASPHALT.lightened(0.38), NeonPalette.NEON_CYAN.darkened(0.2)]


## Querversatz je Punkt der Polylinie (gemittelte Normale, Länge 1).
static func normals(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in line.size():
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, line.size() - 1)]
		var d := (b - a).normalized()
		out.append(Vector2(-d.y, d.x))
	return out


## Baut nur die Kacheln [only] (Menge Vector2i) neu; die anderen bleiben.
func rebuild_tiles(map: MapData, only: Array) -> void:
	var want := {}
	for t: Vector2i in only:
		want[t] = true
		var old := get_node_or_null("Strasse_%d_%d" % [t.x, t.y])
		if old != null:
			remove_child(old)
			old.queue_free()
	_only = want
	var mat := _material()
	var idx := MapGeometry.node_index(map)
	var tiles := {}
	for seg: Dictionary in map.segments:
		var line := MapGeometry.polyline(seg, idx)
		if line.size() >= 2:
			_add_segment(tiles, line, seg)
	_only = {}
	for t: Vector2i in tiles:
		_add_tile(t, tiles[t], mat)
	tile_count = get_child_count()


func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	return mat


func _add_tile(t: Vector2i, arrays: Array, mat: ShaderMaterial) -> void:
	var inst := MeshInstance3D.new()
	inst.name = "Strasse_%d_%d" % [t.x, t.y]
	inst.mesh = _mesh(arrays)
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _add_segment(tiles: Dictionary, line: PackedVector2Array, seg: Dictionary) -> void:
	var width := MapGeometry.width_of(seg)
	var cols := colors_of(seg)
	_line = line
	_nrm = normals(line)
	for i: int in range(line.size() - 1):
		var t := BuildTiles.tile_of((line[i] + line[i + 1]) * 0.5)
		if not _only.is_empty() and not _only.has(t):
			continue
		if not tiles.has(t):
			tiles[t] = _new_arrays()
		var arr: Array = tiles[t]
		_strip(arr, i, 0.0, width, cols[0], 0.0)
		if width >= MIN_LINES or str(seg.get("kind", "")) != "strasse":
			var half := width * 0.5
			_strip(arr, i, -half + EDGE * 0.5, EDGE, cols[1], 1.0)
			_strip(arr, i, half - EDGE * 0.5, EDGE, cols[1], 1.0)
			if width >= MIN_LINES and str(seg.get("kind", "")) == "strasse":
				_strip(arr, i, 0.0, CENTER, NeonPalette.NEON_YELLOW.darkened(0.3), 1.0)


func _lift_at(q: Vector2) -> float:
	return 0.0 if ground == null else maxf(ground.height_at(q.x, q.y), 0.0) + TERRAIN_AIR


## Streifen von Punkt [i] zu [i]+1, um [offset] seitlich verschoben, [width] breit.
func _strip(arr: Array, i: int, offset: float, width: float, color: Color, glow: float) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var y := LIFT + glow * 0.02
	var base := v.size()
	for k: int in 2:
		var p := _line[i + k]
		var n := _nrm[i + k]
		for side: float in [-1.0, 1.0]:
			var q := p + n * (offset + side * width * 0.5)
			v.append(Vector3(q.x, y + _lift_at(q), q.y))
			c.append(color)
			uv.append(Vector2(glow, 0.0))
	ix.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	triangle_count += 2


static func _new_arrays() -> Array:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	a[Mesh.ARRAY_COLOR] = PackedColorArray()
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	a[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return a


static func _mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
