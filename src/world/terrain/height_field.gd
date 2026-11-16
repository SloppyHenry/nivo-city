class_name HeightField
extends RefCounted
## Das Höhenfeld der Weltkarte: Metadaten aus `world_map.json`, Höhen aus `heightmap.f32`.
##
## Rein (keine Nodes). Höhen in Metern über Meer; `world_y = height - DATUM` ist
## der Spielkoordinaten-Y. Das Raster der Stadt bleibt auf dem Datum liegen (Y 0).

const DATUM: float = 212.0
const MAP_PATH: String = "res://resources/world/world_map.json"

var size: int = 0
var cell: float = 0.0
var origin: Vector2 = Vector2(-5000.0, -5000.0)
var heights: PackedFloat32Array = PackedFloat32Array()


## Liest den heightmap-Block des JSON und die f32-Datei im selben Ordner.
## Bei fehlender oder kaputter Datei: push_error und null.
static func load_file(map_path: String = MAP_PATH) -> HeightField:
	var map_text := _read_text(map_path)
	var meta := _height_meta(map_text)
	if meta.is_empty():
		push_error("Höhenfeld-Metadaten fehlen in %s." % map_path)
		return null
	var grid_size: int = int(meta.get("size", 0))
	var grid_cell: float = float(meta.get("cell", 0.0))
	if grid_size <= 1 or grid_cell <= 0.0:
		push_error("Höhenfeld-Metadaten sind ungültig.")
		return null
	var raw := PackedByteArray()
	var data_path := "%s/%s" % [map_path.get_base_dir(), String(meta.get("file", ""))]
	var data_file := FileAccess.open(data_path, FileAccess.READ)
	if data_file != null:
		raw = data_file.get_buffer(grid_size * grid_size * 4)
	var heights: PackedFloat32Array = raw.to_float32_array()
	if heights.size() != grid_size * grid_size:
		push_error(
			"Höhenfeld-Datei hat %d Werte, erwartet %d." % [heights.size(), grid_size * grid_size]
		)
		return null
	var origin_raw: Array = meta.get("origin", [])
	var field := HeightField.new()
	field.size = grid_size
	field.cell = grid_cell
	field.origin = Vector2(float(origin_raw[0]), float(origin_raw[1]))
	field.heights = heights
	return field


## Höhe in Metern über Meer an (x, z); bilinear interpoliert, an den Rand geklemmt.
func height_at(x: float, z: float) -> float:
	var fx := _column_of(x, origin.x)
	var fz := _column_of(z, origin.y)
	var i := int(fx)
	var j := int(fz)
	var i2 := mini(i + 1, size - 1)
	var j2 := mini(j + 1, size - 1)
	var tx := fx - float(i)
	var tz := fz - float(j)
	var row0 := _row_offset(j)
	var row1 := _row_offset(j2)
	var h00: float = heights[row0 + i]
	var h10: float = heights[row0 + i2]
	var h01: float = heights[row1 + i]
	var h11: float = heights[row1 + i2]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


## Spielkoordinaten-Y: Höhe minus Datum. Die Rasterstadt bleibt so auf Y 0.
func world_y(x: float, z: float) -> float:
	return height_at(x, z) - DATUM


## Terrainnormalale aus Zentraldifferenzen über je eine Zellbreite.
func normal_at(x: float, z: float) -> Vector3:
	var dx := height_at(x + cell, z) - height_at(x - cell, z)
	var dz := height_at(x, z + cell) - height_at(x, z - cell)
	return Vector3(-dx, 2.0 * cell, -dz).normalized()


## Spalte der Gitterachse [axis], geklemmt auf [0, size - 1].
func _column_of(world: float, axis: float) -> float:
	return clampf((world - axis) / cell, 0.0, float(size - 1))


## Der Array-Index der Zeile [j] (row-major: Zeile j = z-Richtung).
func _row_offset(j: int) -> int:
	return j * size


## Den Text einer Datei; leer wenn die Datei nicht geöffnet werden kann.
static func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	return file.get_as_text()


## Der heightmap-Block als Dictionary; leer wenn das JSON fehlerhaft ist.
static func _height_meta(map_text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(map_text)
	if parsed is not Dictionary:
		return {}
	var meta: Dictionary = parsed.get("heightmap", {})
	return meta
