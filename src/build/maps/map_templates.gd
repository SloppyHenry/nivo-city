class_name MapTemplates
extends RefCounted
## Karten-Vorlagen (B6): leeres Land, Hauptachsen, Neontal-Kopie und Gelände.
## Erzeugt ausschließlich [MapData]; jede Vorlage besteht die [MapValidator]-Prüfung.

const KIND_EMPTY := &"leer"
const KIND_CROSS := &"hauptachsen"
const KIND_NEONTAL := &"neontal"
const KIND_GENERATED := &"generiert"
const MARGIN := 400.0
const AXIS_NODES := 5

const SIZES: Dictionary = {
	1: Vector2(1100.0, 1100.0),
	2: Vector2(2100.0, 2100.0),
	3: Vector2(2890.0, 1870.0),
}


## Neue Karte [kind] der Größe [size_km] (1, 2 oder 3 km) mit [seed].
static func create(kind: StringName, size_km: int, seed: int, display_name: String) -> MapData:
	var map := _blank(size_km, seed, display_name)
	match kind:
		KIND_CROSS:
			_cross(map)
		KIND_NEONTAL:
			return _neontal(display_name, seed)
		KIND_GENERATED:
			map.terrain = _terrain(map, seed)
		_:
			pass
	return map


static func _blank(size_km: int, seed: int, display_name: String) -> MapData:
	var size: Vector2 = SIZES.get(clampi(size_km, 1, 3), SIZES[1])
	var m := MapData.new()
	m.map_name = display_name
	m.size = size
	var half := size * 0.5
	m.bounds = Rect2(-half.x, -half.y, size.x, size.y)
	m.half_extent = mini(452.0, half.x - 40.0)
	m.start_seed = seed
	m.player_start = {"x": 0.0, "z": 0.0, "rot": 0.0, "gesetzt": true}
	return m


static func _cross(map: MapData) -> void:
	var half := map.size.x * 0.5 - 60.0
	var step := 2.0 * half / float(AXIS_NODES - 1)
	var id := 0
	var vertical: Array[int] = []
	vertical.resize(AXIS_NODES)
	for i: int in AXIS_NODES:
		var v := -half + float(i) * step
		map.nodes.append({"id": id, "x": v, "z": 0.0, "y": 0.0})
		if absf(v) < 0.001:
			vertical[i] = id
		id += 1
	for i: int in AXIS_NODES:
		var v := -half + float(i) * step
		if absf(v) < 0.001:
			continue
		map.nodes.append({"id": id, "x": 0.0, "z": v, "y": 0.0})
		vertical[i] = id
		id += 1
	for i: int in AXIS_NODES - 1:
		map.segments.append(_segment(i, i + 1, "MAIN", "Waagerechte %d" % (i + 1)))
		map.segments.append(
			_segment(vertical[i], vertical[i + 1], "MAIN", "Senkrechte %d" % (i + 1))
		)


static func _segment(a: int, b: int, cls: String, label: String) -> Dictionary:
	return {
		"id": a * 1000 + b,
		"a": a,
		"b": b,
		"class": cls,
		"kind": "strasse",
		"name": label,
		"points": [],
	}


## Kopie der mitgelieferten Karte, nur der Anzeigename (und der Seed) wechselt.
static func _neontal(display_name: String, seed: int) -> MapData:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	if map == null:
		return _blank(3, seed, display_name)
	map.map_name = display_name
	map.start_seed = seed
	return map


## Gelände wie im Bau-Modus, aber ohne Szene: Generator synchron laufen lassen.
static func _terrain(map: MapData, seed: int) -> Dictionary:
	var field := HeightField.create(map.bounds.grow(MARGIN))
	var gen := TerrainGenerator.new()
	gen.seed_value = seed
	gen.hills = 0.5
	gen.mountains = 0.3
	gen.valleys = 0.4
	gen.start(field)
	gen.finish()
	return TerrainCodec.encode(field)
