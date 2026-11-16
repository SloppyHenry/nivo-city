class_name TerrainMesher
extends RefCounted
## Baut die Mesh-Daten einer Geländekachel von 256 m Kantenlänge: flache Schattierung
## (eigene Eckpunkte je Dreieck), Farben aus `LandUseMap` und `NeonPalette`, ein 2 m
## Randstreifen gegen LOD-Risse. Rein: kein Node, keine Materialien außer der geteilten.
## Eckpunkte innerhalb des Stadt-Rasters ±452 werden an die nächste Kante geschoben;
## zerfallene Dreiecke bleiben weg, die Stadt hat ihre eigene Erde.

const TILE := 256.0
const STEPS: Array[int] = [4, 8, 16, 32]
const GRID_HALF := 452.0
const SKIRT := 2.0
const ROCK_DEG := 35.0
const ROCK_RANGE := 25.0
const SNOW_SEA := 1650.0
const SNOW_RANGE := 250.0
const TINT_FROM := 260.0
const TINT_SPAN := 900.0
const TINT_WEIGHT := 0.35
const AREA_LIMIT := 0.0001


## Die gesammelten Daten einer Kachel; die Packed-Arrays wachsen ohne Kopie.
class Tile:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	## Farb-Cache je Eckpunkt (x, z) während des Baus; spart doppelte _colour-Aufrufe.
	var color_cache: Dictionary = {}
	## Absenkung der Kachel (horizon-Mesh); Korridor der Regionsstraßen (W2.3).
	var drop: float = 0.0
	var corridor: RoadCorridor = null


static var _material: StandardMaterial3D = null


## Zellen je Kachel bei einem Schritt.
static func cell_count(step: int) -> int:
	return int(TILE / float(step))


## Die Zell-Zahl eines Rechtecks im Schritt [step]; mindestens eine Zelle.
static func area_cells(from: Vector2, to: Vector2, step: float) -> Vector2i:
	var cells := Vector2i(int((to.x - from.x) / step), int((to.y - from.y) / step))
	return Vector2i(maxi(cells.x, 1), maxi(cells.y, 1))


## Die Eckpunkte eines Rechtecks in beliebigem Schritt: keine Kanten-Streifen,
## die Höhen sind um [drop] tiefer gedreht, zerfallende Flächen bleiben weg.
static func build_area(
	field: HeightField,
	uses: LandUseMap,
	from: Vector2,
	to: Vector2,
	step: float,
	drop: float = 0.0,
	corridor: RoadCorridor = null
) -> Tile:
	var tile := Tile.new()
	tile.drop = drop
	tile.corridor = corridor
	var cells := area_cells(from, to, step)
	for row: int in range(cells.y):
		for col: int in range(cells.x):
			var x0 := from.x + float(col) * step
			var z0 := from.y + float(row) * step
			var corners: Array = [
				_corner(tile, field, x0, z0),
				_corner(tile, field, x0 + step, z0),
				_corner(tile, field, x0 + step, z0 + step),
				_corner(tile, field, x0, z0 + step),
			]
			_add_quad_points(tile, field, uses, corners)
	return tile


## Eckpunkte einer Kachel ohne Stadtgebiet: 6 je Quad plus 24 je Randstreifen-Zelle.
static func vertex_count(step: int) -> int:
	var cells := cell_count(step)
	return 6 * cells * cells + 24 * cells


## Die Mesh-Daten einer Kachel mit dem Ursprung [origin] und dem Schritt [step].
static func build_tile(
	field: HeightField, uses: LandUseMap, origin: Vector2, step: int, corridor: RoadCorridor = null
) -> Tile:
	var tile := Tile.new()
	tile.corridor = corridor
	var cells := cell_count(step)
	for row: int in range(cells):
		for col: int in range(cells):
			_add_quad(tile, field, uses, origin, col, row, step)
	_add_skirt(tile, field, uses, origin, step)
	return tile


## Ein ArrayMesh aus den gesammelten Daten, eine matte Surface mit Vertexfarben.
static func mesh_from(tile: Tile) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tile.verts
	arrays[Mesh.ARRAY_NORMAL] = tile.normals
	arrays[Mesh.ARRAY_COLOR] = tile.colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat())
	return mesh


## Die Höhe der Eckpunkte auf einer Linie: Achse 0 = x, Achse 1 = z; der Wert der
## anderen Achse ist der Schlüssel (int(rund(coord * 100))), der Wert ist y.
static func heights_along(tile: Tile, axis: int, value: float) -> Dictionary:
	var heights := Dictionary()
	for vert: Vector3 in tile.verts:
		var fixed: float = vert.x if axis == 0 else vert.z
		if absf(fixed - value) > 0.01:
			continue
		var along: float = vert.z if axis == 0 else vert.x
		heights[int(round(along * 100.0))] = vert.y
	return heights


## Ein Quad der Kachel bei (col, row); zerfallende Quad werden übersprungen.
## Die Eckpunkt-Farben kommen aus dem Cache der Kachel (jede Ecke nur einmal).
static func _add_quad(
	tile: Tile, field: HeightField, uses: LandUseMap, origin: Vector2, col: int, row: int, step: int
) -> void:
	var x0 := origin.x + float(col) * float(step)
	var z0 := origin.y + float(row) * float(step)
	var x1 := x0 + float(step)
	var z1 := z0 + float(step)
	var corners: Array = [
		_corner(tile, field, x0, z0),
		_corner(tile, field, x1, z0),
		_corner(tile, field, x1, z1),
		_corner(tile, field, x0, z1),
	]
	_add_quad_points(tile, field, uses, corners)


## Zwei Dreiecke aus einem Quad; zerfallende Dreiecke bleiben vor der Farberechnung weg.
static func _add_quad_points(
	tile: Tile, field: HeightField, uses: LandUseMap, corners: Array
) -> void:
	_face_cached(tile, field, uses, [corners[0], corners[1], corners[2]])
	_face_cached(tile, field, uses, [corners[0], corners[2], corners[3]])


## Ein Dreieck mit Farben aus dem Kachel-Cache; zerfallende Dreiecke kosten keine Farbe.
static func _face_cached(tile: Tile, field: HeightField, uses: LandUseMap, points: Array) -> void:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	if (b - a).cross(c - a).length() < AREA_LIMIT:
		return
	var colors: Array = []
	for point: Vector3 in points:
		colors.append(_cached_colour(tile, field, uses, point))
	_face(tile, points, colors)


## Die Farbe eines Eckpunktes aus dem Kachel-Cache; rechnet sie nur einmal je Ecke.
static func _cached_colour(
	tile: Tile, field: HeightField, uses: LandUseMap, point: Vector3
) -> Color:
	var key := Vector2(point.x, point.z)
	if tile.color_cache.has(key):
		return tile.color_cache[key]
	var color := _colour(field, uses, point)
	tile.color_cache[key] = color
	return color


## Der Randstreifen um alle vier Kanten: 2 m nach außen, Höhe aus dem Höhenfeld.
static func _add_skirt(
	tile: Tile, field: HeightField, uses: LandUseMap, origin: Vector2, step: int
) -> void:
	_skirt_band(tile, field, uses, 0, 0.0, -1.0, origin, step)
	_skirt_band(tile, field, uses, 0, TILE, 1.0, origin, step)
	_skirt_band(tile, field, uses, 1, 0.0, -1.0, origin, step)
	_skirt_band(tile, field, uses, 1, TILE, 1.0, origin, step)


## Ein Streifen entlang einer Kante: [axis] = Achse der Kante (0 = x, 1 = z),
## [edge] = Abstand der Kante im Kachel-Raster, [out] = -1 oder 1 für die Außenseite.
static func _skirt_band(
	tile: Tile,
	field: HeightField,
	uses: LandUseMap,
	axis: int,
	edge: float,
	out: float,
	origin: Vector2,
	step: int
) -> void:
	var at := origin.x + edge if axis == 0 else origin.y + edge
	var outer := at + out * SKIRT
	var base := origin.y if axis == 0 else origin.x
	for i: int in range(cell_count(step)):
		var low := base + float(i) * float(step)
		var high := low + float(step)
		var inner_low := _along(axis, at, low)
		var inner_high := _along(axis, at, high)
		var outer_low := _along(axis, outer, low)
		var outer_high := _along(axis, outer, high)
		var corners: Array = [
			_corner(tile, field, inner_low.x, inner_low.y),
			_corner(tile, field, inner_high.x, inner_high.y),
			_corner(tile, field, outer_high.x, outer_high.y),
			_corner(tile, field, outer_low.x, outer_low.y),
		]
		_add_quad_points(tile, field, uses, corners)


## Punkt auf einer Kante: Achse 0 setzt x auf [at], Achse 1 setzt z auf [at].
static func _along(axis: int, at: float, along: float) -> Vector2:
	return Vector2(at, along) if axis == 0 else Vector2(along, at)


## Ein Dreieck aus Punkten und Farben; die Reihenfolge wird gedreht, damit die
## Normale nach oben zeigt. Zerfallende Dreiecke bleiben weg.
static func _face(tile: Tile, points: Array, colors: Array) -> void:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var normal := (b - a).cross(c - a)
	if normal.length() < AREA_LIMIT:
		return
	if normal.y < 0.0:
		points = [a, c, b]
		colors = [colors[0], colors[2], colors[1]]
		normal = -normal
	normal = normal.normalized()
	for i: int in range(3):
		tile.verts.append(points[i])
		tile.normals.append(normal)
		tile.colors.append(colors[i])


## Der Eckpunkt einer Kachel: geschoben aus dem Stadt-Raster; Höhe aus dem
## Höhenfeld, im Straßenkorridor auf die Straßenhöhe gemischt (nicht an Brücken).
static func _corner(tile: Tile, field: HeightField, x: float, z: float) -> Vector3:
	var point := _push_out(x, z)
	var y := field.world_y(point.x, point.y) - tile.drop
	if tile.corridor != null:
		var q: Dictionary = tile.corridor.query(point.x, point.y)
		if float(q.weight) > 0.0 and not q.bridge:
			y = lerpf(y, float(q.y), float(q.weight))
	return Vector3(point.x, y, point.y)


## Punkte innerhalb ±452 (beide Achsen) werden auf die nächste Kante des
## Stadt-Rasters geschoben; Punkte nur einer Achse innen bleiben liegen.
static func _push_out(x: float, z: float) -> Vector2:
	if absf(x) >= GRID_HALF or absf(z) >= GRID_HALF:
		return Vector2(x, z)
	var edge_x := -GRID_HALF if x < 0.0 else GRID_HALF
	var edge_z := -GRID_HALF if z < 0.0 else GRID_HALF
	if GRID_HALF - absf(x) <= GRID_HALF - absf(z):
		return Vector2(edge_x, z)
	return Vector2(x, edge_z)


## Die Terrain-Farbe eines Punktes: Landnutzung, Höhendon, Fels, Schnee.
static func _colour(field: HeightField, uses: LandUseMap, point: Vector3) -> Color:
	var use := uses.use_at(point.x, point.z)
	var color := NeonPalette.TERRAIN_COLORS[use]
	var sea := field.height_at(point.x, point.z)
	var tint := clampf((sea - TINT_FROM) / TINT_SPAN, 0.0, 1.0)
	color = color.lerp(NeonPalette.HILL_EDGE, tint * TINT_WEIGHT)
	var slope := rad_to_deg(field.normal_at(point.x, point.z).angle_to(Vector3.UP))
	if slope > ROCK_DEG:
		color = color.lerp(
			NeonPalette.TERRAIN_ROCK, clampf((slope - ROCK_DEG) / ROCK_RANGE, 0.0, 1.0)
		)
	if sea > SNOW_SEA:
		color = color.lerp(
			NeonPalette.TERRAIN_SNOW, clampf((sea - SNOW_SEA) / SNOW_RANGE, 0.0, 1.0)
		)
	return color


## Das matte Material der Gelände-Meshes; wird geteilt.
static func _mat() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 1.0
		_material.cull_mode = BaseMaterial3D.CULL_BACK
	return _material
