class_name ZoneChunk
extends Node3D
## Container für eine Gruppe von Blockfächern derselben Zone.
##
## Der [ZoneStreamer] entscheidet über die Sichtbarkeit; der Chunk kennt nur
## seine Zone und die Fachindizes. Die Gruppefaeassst mehrere Fächer, damit pro
## Zone wenig Chunks und damit wenige Draw Calls entstehen.
##
## Kinder entstehen erst beim Bau der Zone-Requisiten (Paket 11.4 bis 11.8).

const CELL_SIZE := 40.0

## Zone-Enum-Wert der Gruppe.
var zone: int = ZoneMap.Zone.SUBURB
## Fachindex der Gruppe (kleinster Index der Gruppe).
var cell_index: int = 0
## Alle Fachindizes der Gruppe, aufsteigend.
var cell_indices: Array[int] = []
## Rechteck aller Fächer der Gruppe (min_x/min_z und Breite x Tiefe).
var rect: Rect2 = Rect2(Vector2(0.0, 0.0), Vector2(CELL_SIZE, CELL_SIZE))
## Mittelpunkt des Gruppenrects in der xz-Ebene.
var origin: Vector2 = Vector2.ZERO
## Chunks, die immer sichtbar bleiben (zum Beispiel der Horizont).
var always_visible := false


## Fachrect eines Blockfachindex (ein Fach pro Chunk, Gruppe durch [build]).
static func build(map: ZoneMap, index: int) -> ZoneChunk:
	var chunk := ZoneChunk.new()
	chunk.zone = map.zones[index]
	chunk.cell_index = index
	chunk.cell_indices = [index]
	chunk.rect = map.cell_rect(index)
	chunk.origin = chunk.rect.get_center()
	return chunk


## Gruppen aus je [cells_per_chunk] aufsteigenden Fachindizen derselben Zone.
static func build_groups(map: ZoneMap, cells_per_chunk: int) -> Array[ZoneChunk]:
	var chunks: Array[ZoneChunk] = []
	for zone: int in ZoneMap.Zone.size():
		var cells := map.cells_of_zone(zone)
		var group: Array[int] = []
		for index: int in cells:
			group.append(index)
			if group.size() < maxi(cells_per_chunk, 1):
				continue
			chunks.append(_group_chunk(map, group, zone))
			group = []
		if not group.is_empty():
			chunks.append(_group_chunk(map, group, zone))
	return chunks


## Ein Chunk fuer eine Gruppe von Fachindizen: Zone, Rect und Mittelpunkt.
static func _group_chunk(map: ZoneMap, group: Array[int], zone: int) -> ZoneChunk:
	var chunk := ZoneChunk.new()
	chunk.zone = zone
	chunk.cell_index = group[0]
	chunk.cell_indices = group
	var rect := map.cell_rect(group[0])
	for index: int in group:
		rect = rect.merge(map.cell_rect(index))
	chunk.rect = rect
	chunk.origin = rect.get_center()
	return chunk


## Blendet den Chunk samt allen Kindern ein oder aus.
func set_active(active: bool) -> void:
	visible = active
