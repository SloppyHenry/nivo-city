extends "res://tests/test_case.gd"
## Tests für die Aufhellung der Vertexfarben in CharacterMesh.
##
## Godot speichert Vertexfarben mit 8 Bit und klemmt HDR-Werte beim Speichern
## auf 1.0; alle Farbvergleiche daher mit Speicher-Toleranz bzw. Speicher-Werten.

## Zellgröße der Test-Voxel.
const CELL: float = 0.1

## Toleranz für Vergleiche gegen die mit 8 Bit gespeicherten Vertexfarben.
const STORAGE_TOLERANCE: float = 0.004

## Obergrenze, die Godot beim Speichern von Vertexfarben auf HDR-Werte anlegt.
const CHANNEL_MAX: float = 1.0


## Baut ein Mesh aus einem einzelnen Voxel mit Farbe und Energie.
func _mesh(color: Color, energy: float) -> ArrayMesh:
	var model: VoxelModel = VoxelModel.create(Vector3i.ONE, CELL)
	var idx: int = model.add_color(color, energy)
	model.set_voxel(Vector3i.ZERO, idx)
	return CharacterMesh.build(model)


## Liefert die Vertexfarben einer Surface.
func _colors(mesh: ArrayMesh, surface: int) -> PackedColorArray:
	var arrays: Array = mesh.surface_get_arrays(surface)
	return arrays[Mesh.ARRAY_COLOR] as PackedColorArray


## Farbe so, wie Godot sie im Mesh speichert (HDR auf CHANNEL_MAX geklemmt).
func _stored(color: Color) -> Color:
	return Color(
		minf(color.r, CHANNEL_MAX), minf(color.g, CHANNEL_MAX), minf(color.b, CHANNEL_MAX), color.a
	)


## Matte Surfaces bekommen das aufgehellte Material mit Eigenglanz.
func test_matte_surface_gets_lit_material() -> void:
	var mesh: ArrayMesh = _mesh(NeonPalette.ASPHALT, 0.0)
	assert_eq(mesh.get_surface_count(), 1)
	var mat: StandardMaterial3D = mesh.surface_get_material(0) as StandardMaterial3D
	assert_true(mat != null, "Matte Surface hat kein StandardMaterial3D.")
	assert_true(mat.vertex_color_use_as_albedo, "Vertexfarben nicht als Albedo genutzt.")
	assert_true(mat.emission_enabled, "Eigenglanz nicht aktiviert.")


## Sehr dunkle Farben werden auf den Mindestwert gehoben und bleiben unter 1.0.
func test_dark_color_gets_floor() -> void:
	var mesh: ArrayMesh = _mesh(NeonPalette.ASPHALT, 0.0)
	for c: Color in _colors(mesh, 0):
		assert_true(
			c.r >= CharacterMesh.FIGURE_FLOOR - STORAGE_TOLERANCE, "Rot unter dem Mindestwert."
		)
		assert_true(
			c.g >= CharacterMesh.FIGURE_FLOOR - STORAGE_TOLERANCE, "Grün unter dem Mindestwert."
		)
		assert_true(
			c.b >= CharacterMesh.FIGURE_FLOOR - STORAGE_TOLERANCE, "Blau unter dem Mindestwert."
		)
		assert_true(c.r <= CHANNEL_MAX, "Rot über 1.0.")
		assert_true(c.g <= CHANNEL_MAX, "Grün über 1.0.")
		assert_true(c.b <= CHANNEL_MAX, "Blau über 1.0.")
	assert_true(_colors(mesh, 0)[0].r > NeonPalette.ASPHALT.r, "Aufhellung bleibt dunkel.")


## Sehr helle Farben werden auf 1.0 begrenzt, nicht weiter aufgehellt.
func test_bright_color_is_clamped() -> void:
	var mesh: ArrayMesh = _mesh(NeonPalette.MOON, 0.0)
	for c: Color in _colors(mesh, 0):
		assert_true(c.r >= 1.0 - STORAGE_TOLERANCE, "Rot nicht aufgehellt.")
		assert_true(c.g >= 1.0 - STORAGE_TOLERANCE, "Grün nicht aufgehellt.")
		assert_true(c.b >= 1.0 - STORAGE_TOLERANCE, "Blau nicht aufgehellt.")
		assert_true(c.r <= CHANNEL_MAX, "Rot über 1.0.")


## Der Alpha-Kanal der Vertexfarben bleibt unverändert.
func test_alpha_is_kept() -> void:
	var mesh: ArrayMesh = _mesh(NeonPalette.ASPHALT, 0.0)
	for c: Color in _colors(mesh, 0):
		assert_true(c.a == NeonPalette.ASPHALT.a, "Alpha verändert.")


## Leuchtende Surfaces behalten Shader-Material und Farben unverändert.
func test_emissive_surface_untouched() -> void:
	var hdr_color: Color = NeonPalette.hdr(NeonPalette.NEON_CYAN, 2.0)
	var mesh: ArrayMesh = _mesh(hdr_color, 2.0)
	assert_eq(mesh.get_surface_count(), 1)
	assert_true(mesh.surface_get_material(0) is ShaderMaterial, "Kein ShaderMaterial.")
	assert_false(mesh.surface_get_material(0) is StandardMaterial3D, "Surface aufgehellt.")
	var expected: Color = _stored(hdr_color)
	for c: Color in _colors(mesh, 0):
		assert_true(absf(c.r - expected.r) <= STORAGE_TOLERANCE, "Rot verändert.")
		assert_true(absf(c.g - expected.g) <= STORAGE_TOLERANCE, "Grün verändert.")
		assert_true(absf(c.b - expected.b) <= STORAGE_TOLERANCE, "Blau verändert.")
