class_name MapCodec
extends RefCounted
## Converts [MapData] to/from the JSON dictionary of `karte.json`.
## [method from_dict] requires a passed [MapValidator] check.


## Dictionary for `karte.json`.
static func to_dict(m: MapData) -> Dictionary:
	var out := {
		"version": 1.0,
		"name": m.map_name,
		"groesse": {"breite": m.size.x, "tiefe": m.size.y},
		"grenzen": _rect_out(m.bounds),
		"kern_halb": m.half_extent,
		"startwert": float(m.start_seed),
		"spieler_start": m.player_start,
		"max_steigung": m.max_grade.slice(0, StreetGrades.STORED),
		"knoten": m.nodes,
		"segmente": m.segments,
		"gebiete": m.areas,
		"kanal": m.canal,
		"plaetze": m.plazas,
		"tore": m.gates,
		"wendehammer": m.cul_de_sacs,
		"gebaeude":
		{
			"gesetzt": m.buildings_placed,
			"entfernt": m.buildings_removed,
			"startwert": float(m.building_seed),
		},
		"gruen": {"flaechen": m.greenery_areas, "objekte": m.greenery_objects},
		"props": m.props,
		"haltepunkte": m.stops,
		"viertel": m.districts,
	}
	if not m.terrain.is_empty():
		out["gelaende"] = m.terrain
	# Written only with content, so older maps stay byte for byte the same.
	for pair: Array in [["zonen", m.zones], ["orte", m.places], ["starts", m.starts]]:
		if not (pair[1] as Array).is_empty():
			out[pair[0]] = pair[1]
	if not MapEnvironment.is_default(m.environment):
		out[MapEnvironment.KEY] = MapEnvironment.sanitize(m.environment)
	if not MapEdge.stored(m.edge).is_empty():
		out[MapEdge.KEY] = MapEdge.stored(m.edge)
	if MapMetro.used(m.metro):
		out[MapMetro.KEY] = m.metro
	out["version"] = float(MapFeatures.version_for(out))
	if out["version"] >= MapFeatures.FEATURE_VERSION:
		out["braucht"] = MapFeatures.used(out)
	return out


## Map from a checked dictionary.
static func from_dict(d: Dictionary) -> MapData:
	var m := MapData.new()
	m.version = int(d.get("version", MapData.VERSION))
	for n: Variant in d.get("braucht", []):
		m.needs.append(str(n))
	m.map_name = str(d.get("name", ""))
	var g: Dictionary = d.get("groesse", {})
	m.size = Vector2(float(g.get("breite", 0.0)), float(g.get("tiefe", 0.0)))
	var b: Array = d.get("grenzen", [0.0, 0.0, 0.0, 0.0])
	m.bounds = Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
	m.half_extent = float(d.get("kern_halb", 0.0))
	m.start_seed = int(d.get("startwert", 0))
	m.player_start = _dict(d.get("spieler_start", {"x": 0.0, "z": 0.0, "rot": 0.0}))
	for v: Variant in d.get("max_steigung", []):
		m.max_grade.append(float(v))
	m.nodes = _dicts(d.get("knoten", []))
	m.segments = _dicts(d.get("segmente", []))
	m.areas = _dicts(d.get("gebiete", []))
	for v: Variant in d.get("kanal", []):
		m.canal.append(float(v))
	m.plazas = _dicts(d.get("plaetze", []))
	m.gates = _dicts(d.get("tore", []))
	m.cul_de_sacs = _dicts(d.get("wendehammer", []))
	var bd: Dictionary = d.get("gebaeude", {})
	m.buildings_placed = _dicts(bd.get("gesetzt", []))
	m.buildings_removed = _dicts(bd.get("entfernt", []))
	m.building_seed = int(bd.get("startwert", 0))
	var gr: Dictionary = d.get("gruen", {})
	m.greenery_areas = _dicts(gr.get("flaechen", []))
	m.greenery_objects = _dicts(gr.get("objekte", []))
	m.props = _dicts(d.get("props", []))
	m.stops = _dicts(d.get("haltepunkte", []))
	m.districts = _dicts(d.get("viertel", []))
	m.terrain = _dict(d.get("gelaende", {}))
	m.zones = _dicts(d.get("zonen", []))
	m.places = _dicts(d.get("orte", []))
	m.starts = _dicts(d.get("starts", []))
	if d.get(MapEnvironment.KEY) is Dictionary:
		m.environment = MapEnvironment.sanitize(d[MapEnvironment.KEY])
	m.edge = MapEdge.stored(_dict(d.get(MapEdge.KEY, {})))
	m.metro = MapMetro.stored(_dict(d.get(MapMetro.KEY, {})))
	return m


static func _rect_out(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.end.x, r.end.y]


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _dicts(v: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if v is Array:
		for e: Variant in v as Array:
			if e is Dictionary:
				out.append(e as Dictionary)
	return out
