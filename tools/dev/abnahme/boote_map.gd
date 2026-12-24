class_name BooteMap
extends RefCounted
## Test map of the boat pictures: the waters of [WasserbauMap] (river x = -250 with a quay wall,
## harbour basin, lake) plus a street bridge high enough for boats and four berths.

const BRIDGE_Z := 60.0
const BRIDGE_Y := 6.2


## Creates and saves the map; returns its folder.
static func create() -> String:
	var m := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Boote")
	var field := WasserbauMap.field(m.bounds.grow(MapTemplates.MARGIN))
	m.terrain = TerrainCodec.encode(field)
	_bridge(m)
	WaterQuery.use_field(field)
	var probe := BoatPhysics.new()
	probe.use_world(null)
	for p: Vector2 in [Vector2(-240, 0), Vector2(-240, -16), Vector2(-239, -350), Vector2(230, 14)]:
		var pose := probe.berth(p)
		print("BOOTE LIEGEPLATZ %s -> %s" % [p, pose])
		if pose != Vector3.INF:
			m.places.append(BoatBerths.mark(pose))
	var id := MapLibrary.save_as(m, "Boote")
	print("BOOTE KARTE gespeichert: '%s' %s" % [id, MapValidator.validate(MapCodec.to_dict(m))])
	return MapLibrary.user_dir(id)


## A street across the river, rising to [constant BRIDGE_Y] over the water.
static func _bridge(m: MapData) -> void:
	var ends := [[-400.0, 2.0], [-100.0, 2.0]]
	var ids: Array[int] = [9001, 9002]
	for i: int in 2:
		m.nodes.append({"id": ids[i], "x": ends[i][0], "z": BRIDGE_Z, "y": ends[i][1]})
	var points := []
	for x: float in [-370.0, -290.0, -270.0, -230.0, -210.0, -130.0]:
		var y := 2.0 if x < -360.0 or x > -140.0 else BRIDGE_Y
		points.append([x, BRIDGE_Z, y])
	var seg := {"id": 9001, "a": ids[0], "b": ids[1], "class": "GRID", "kind": "strasse"}
	seg.merge({"name": "Bootsbrücke", "points": points, "bauart": "bruecke"})
	m.segments.append(seg)
