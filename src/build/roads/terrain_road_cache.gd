class_name TerrainRoadCache
extends RefCounted
## Plattencache der ans Gelände angepassten Straßenzellen einer Karte: Beim ersten Laden rechnet
## der Bau-Modus sie neu (Sekunden), danach kommen sie fertig aus `user://cache/`. Gilt nur für
## den unveränderten Kartenstand beim Laden.

const KIND := "gelaendestrassen"


## Schlüssel: Karteninhalt, Cache-Version und Gelände von [param map].
static func key(map: MapData) -> String:
	var terrain := var_to_bytes(map.terrain).hex_encode().md5_text()
	return PlanCache.key_for(StreetBuilder.PLAN) + terrain


## Ersetzt die Zellen von [param store] durch die gespeicherten; liefert die neu gebauten
## Kacheln, leer ohne passenden Cache.
static func restore(store: RoadStore, map: MapData) -> Array:
	if not store.is_ready():
		return []
	var data := PlanCache.read(PlanCache.active_map(), key(map), KIND)
	if data.is_empty():
		return []
	var cells := {}
	for e: Array in data["cells"]:
		var surf := StreetMesher.Surface.new()
		surf.verts = e[2]
		surf.uvs = e[3]
		surf.indices = e[4]
		surf.normals = e[5]
		surf.tris = surf.indices.size() / 3
		if not cells.has(e[0]):
			cells[e[0]] = {}
		cells[e[0]][e[1]] = surf
	var tiles := {}
	for c: Vector2i in store.cells.keys() + cells.keys():
		tiles[RoadStore.tile_of_cell(c)] = true
	store.cells = cells
	store.flush(tiles.keys())
	return tiles.keys()


## Speichert die Zellen von [param store].
static func save(store: RoadStore, map: MapData) -> bool:
	var list: Array = []
	for c: Vector2i in store.cells:
		for label: String in store.cells[c]:
			var s: StreetMesher.Surface = store.cells[c][label]
			list.append([c, label, s.verts, s.uvs, s.indices, s.normals])
	return PlanCache.write(PlanCache.active_map(), key(map), {"cells": list}, KIND)
