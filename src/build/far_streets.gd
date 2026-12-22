class_name FarStreets
extends Node3D
## Street far stage (one mesh per 128 m tile): asphalt at full width, glowing
## edges and center line in [NeonPalette] colors. Tracks and paths glow in their own color.

const SHADER := preload("res://src/build/far_streets.gdshader")
## Height above the ground in m (above the game's roadway and sidewalk).
const LIFT := 0.35
## Width of the glowing edge and center line in m.
## Extra height above the terrain in m (street embankments and cuttings).
const TERRAIN_AIR := 2.5
## Extra height above a raised or lowered street in m (its height is known exactly).
const ROAD_AIR := 0.6
const EDGE := 1.6
const CENTER := 0.9
## From this roadway width (m) on there are edge lines and a center line.
const MIN_LINES := 8.0

## Terrain the streets lie on (null = flat); gives some clearance against slopes.
var ground: GroundHeight
var tile_count := 0
var triangle_count := 0
## Build only these tiles (empty = all).
var _only := {}
var _mat: ShaderMaterial
var _line := PackedVector2Array()
var _nrm := PackedVector2Array()
## Street heights along [member _line] of a raised or lowered street (empty: on the terrain).
var _ys := PackedFloat32Array()


## Builds the tile meshes from the segments of [map]; returns the number of tiles.
func build(map: MapData) -> int:
	var mat := _material()
	var idx := MapGeometry.node_index(map)
	var tiles := {}
	for seg: Dictionary in map.segments:
		var line := MapGeometry.polyline(seg, idx)
		if line.size() >= 2:
			_add_segment(tiles, line, seg)
	for t: Vector2i in tiles:
		var arrays: Array = tiles[t]
		var inst := MeshInstance3D.new()
		inst.layers = 1 << (CityMirror.EDITOR_LAYER - 1)
		inst.name = "Strasse_%d_%d" % [t.x, t.y]
		inst.mesh = _mesh(arrays)
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	tile_count = tiles.size()
	return tile_count


## Colors (roadway, line) per segment type.
static func colors_of(seg: Dictionary) -> Array[Color]:
	match str(seg.get("kind", "")):
		"gleis":
			return [NeonPalette.ASPHALT.lightened(0.1), NeonPalette.NEON_ORANGE]
		"parkweg":
			return [NeonPalette.ASPHALT.lightened(0.18), NeonPalette.NEON_GREEN.darkened(0.3)]
		"bruecke":
			return [NeonPalette.ASPHALT.lightened(0.2), NeonPalette.NEON_CYAN]
	return [NeonPalette.ASPHALT.lightened(0.38), NeonPalette.NEON_CYAN.darkened(0.2)]


## Material of the tiles (the working light dims its glow).
func materials() -> Array[ShaderMaterial]:
	return [_material()]


## Lateral offset per polyline point (averaged normal, length 1).
static func normals(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in line.size():
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, line.size() - 1)]
		var d := (b - a).normalized()
		out.append(Vector2(-d.y, d.x))
	return out


## Rebuilds only the tiles [only] (set of Vector2i); the others stay.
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


## The one material of all tiles.
func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


func _add_tile(t: Vector2i, arrays: Array, mat: ShaderMaterial) -> void:
	var inst := MeshInstance3D.new()
	inst.layers = 1 << (CityMirror.EDITOR_LAYER - 1)
	inst.name = "Strasse_%d_%d" % [t.x, t.y]
	inst.mesh = _mesh(arrays)
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _add_segment(tiles: Dictionary, line: PackedVector2Array, seg: Dictionary) -> void:
	var width := MapGeometry.width_of(seg)
	var cols := colors_of(seg)
	_take_line(line, seg)
	for i: int in range(_line.size() - 1):
		var t := BuildTiles.tile_of((_line[i] + _line[i + 1]) * 0.5)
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


## Line of [param seg] for the strips; a street set by hand (bridge, tunnel, ramp) brings
## its profile, so its lines lie on the roadway and not on the ground below or above.
func _take_line(line: PackedVector2Array, seg: Dictionary) -> void:
	_line = line
	_ys = PackedFloat32Array()
	var prof: Variant = seg.get(SegmentProfile.KEY)
	if (
		seg.get(SegmentProfile.HAND, false) == true
		and SegmentProfile.valid(prof, SegmentProfile.length(line))
	):
		_line = PackedVector2Array()
		for p: Vector3 in SegmentProfile.apply(line, prof):
			_line.append(Vector2(p.x, p.z))
			_ys.append(p.y + ROAD_AIR)
	_nrm = normals(_line)


func _lift_at(q: Vector2) -> float:
	return 0.0 if ground == null else maxf(ground.height_at(q.x, q.y), 0.0) + TERRAIN_AIR


## Strip from point [i] to [i]+1, shifted sideways by [offset], [width] wide.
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
			var h := _lift_at(q) if _ys.is_empty() else _ys[i + k]
			v.append(Vector3(q.x, y + h, q.y))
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
