class_name BoatDecks
extends RefCounted
## What a boat must fit under: the road surfaces ([RoadHeight]) and railway tracks around it.

const RAIL_MARK := "Gleis_bed"


## Triangles (three corners each) within [param area] m around [param at].
static func near(
	road: RoadHeight, rails: PackedVector3Array, at: Vector2, area: float
) -> PackedVector3Array:
	var rect := Rect2(at, Vector2.ZERO).grow(area)
	var out := PackedVector3Array() if road == null else road.triangles_in(rect)
	for i: int in range(0, rails.size(), 3):
		var box := Rect2(rails[i].x, rails[i].z, 0.0, 0.0)
		box = box.expand(Vector2(rails[i + 1].x, rails[i + 1].z))
		box = box.expand(Vector2(rails[i + 2].x, rails[i + 2].z))
		if box.grow(0.01).intersects(rect):
			out.append_array([rails[i], rails[i + 1], rails[i + 2]])
	return out


## The track beds of [param streets] ([StreetBuilder]) over water, as triangles.
static func rails(streets: Node) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mi := null if streets == null else streets.get_node_or_null(RAIL_MARK) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return out
	var faces := mi.mesh.get_faces()
	var middles := PackedVector2Array()
	for i: int in range(0, faces.size(), 3):
		var m := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		middles.append(Vector2(m.x, m.z))
	var water := WaterQuery.at_many(middles)
	for i: int in middles.size():
		if water.size() > i * WaterQuery.STRIDE and not is_nan(water[i * WaterQuery.STRIDE]):
			out.append_array(faces.slice(i * 3, i * 3 + 3))
	return out
