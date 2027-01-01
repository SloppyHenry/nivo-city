class_name StreetCovers
extends RefCounted
## Manholes, drains at the kerb, mended patches and cracks on the asphalt: flat squares just above
## it and below the markings (road_cover.gdshader). They lie where the street itself says so
## (no list, nothing random between two loads), away from the junctions. No nodes.

const SHADER: Shader = preload("res://assets/shaders/road_cover.gdshader")
const COVERS := preload("res://assets/textures/ground/road_covers.png")
const NORMALS := preload("res://assets/textures/ground/road_covers_normals.png")
const LABEL := "Strassendeckel"
## Layer of each cover (kind * 2 + variant, tools/dev/bilder/ground_atlas.py) and its size in m.
enum Cover { MANHOLE, DRAIN, CRACK, PATCH }
const SIZES: Array[float] = [1.0, 1.0, 4.0, 2.0]
## Above the asphalt band, below [constant StreetMarkings.LINE_LIFT].
const LIFT := 0.008
## Nothing this close to the end of a street (m): junction, zebra crossing, stop line.
const END := 26.0
## A street is asked every STEP m; share of the places with manhole, patch and crack.
const STEP := 24.0
const MANHOLES := 0.4
const PATCHES := 0.62
const CRACKS := 0.74
## Middle of a drain from the kerb (m): the grate fills half of its square.
const DRAIN_IN := 0.3
const CLASSES: Array[int] = [
	StreetGraph.Class.MAIN,
	StreetGraph.Class.BOULEVARD,
	StreetGraph.Class.COLLECTOR,
	StreetGraph.Class.GRID,
	StreetGraph.Class.LANE,
]


static func build(graph: StreetGraph) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	for e: StreetGraph.Edge in graph.edges:
		if not CLASSES.has(e.cls):
			continue
		var length := StreetMesher.path_length(e.points)
		var s := END
		while s < length - END:
			_station(out, e, s)
			s += STEP
	return out


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var tone := NeonPalette.ASPHALT.srgb_to_linear() * RoadTextures.PATTERN_LIGHT
	mat.set_shader_parameter(&"covers", COVERS)
	mat.set_shader_parameter(&"cover_normals", NORMALS)
	mat.set_shader_parameter(&"gain", Vector3(tone.r, tone.g, tone.b) / RoadTextures.PATTERN_MEAN)
	return mat


## Drains on both sides, and by chance one more cover in a lane.
static func _station(out: StreetMesher.Surface, e: StreetGraph.Edge, s: float) -> void:
	var half := StreetGraph.road_half(e.cls)
	var at: Vector3 = StreetMesher.point_at(e.points, s)[0]
	var roll := _chance(at, 1.0)
	for side: float in [-1.0, 1.0]:
		_cover(out, e, s, side * (half - DRAIN_IN), Cover.DRAIN, 0)
	var lane := half * (0.5 if _chance(at, 2.0) < 0.5 else -0.5)
	var turn := int(_chance(at, 3.0) * 4.0)
	var along := s + STEP * (0.3 + 0.3 * _chance(at, 4.0))
	if roll < MANHOLES:
		_cover(out, e, along, lane, Cover.MANHOLE, turn)
	elif roll < PATCHES:
		_cover(out, e, along, lane, Cover.PATCH, turn)
	elif roll < CRACKS and half >= SIZES[Cover.CRACK]:
		_cover(out, e, along, lane, Cover.CRACK, turn)


## One square at [param s] m along the street and [param lat] m beside its middle.
static func _cover(
	out: StreetMesher.Surface, e: StreetGraph.Edge, s: float, lat: float, kind: int, turn: int
) -> void:
	var half := SIZES[kind] * 0.5
	var y := Vector3.UP * (StreetMesher.Y_OFFSET + LIFT)
	var corners: Array[Vector3] = []
	for along: float in [-half, half]:
		var fr := StreetMesher.point_at(e.points, s + along)
		var d: Vector2 = fr[1]
		var side := Vector3(-d.y, 0.0, d.x)
		for across: float in [-half, half]:
			corners.append((fr[0] as Vector3) + side * (lat + across) + y)
	var layer := kind * 2 + int(_chance(corners[0], 5.0) * 2.0)
	var first := out.uvs.size()
	out.add_quad(corners[0], corners[1], corners[3], corners[2])
	var uv := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	for i: int in 4:
		# The layer travels in the whole part of u, see the shader.
		out.uvs[first + i] = uv[(i + turn) % 4] + Vector2(layer * 2.0, 0.0)


## Random number 0..1 of the place [param p]: the same in the game and in the map editor.
static func _chance(p: Vector3, salt: float) -> float:
	return fposmod(
		sin(roundf(p.x) * 12.9898 + roundf(p.z) * 78.233 + salt * 37.719) * 43758.5453, 1.0
	)
