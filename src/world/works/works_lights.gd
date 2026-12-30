class_name WorksLights
extends RefCounted
## The power station as a landmark: neon rings and red warning lights of the cooling towers and
## the reactor as dots of [AirfieldView]'s kind. In the far stage of the models they are thinner
## than a pixel; the dots never get smaller than a few and cost one draw call, no real light.

const NAME := "Werkslichter"
const TOWER := "kraftwerk/kw_kuehlturm"
const REACTOR := "kraftwerk/kw_reaktor"
## Neon rings: [middle, radius] in the model (m).
const RINGS: Dictionary[String, Array] = {
	TOWER: [Vector3(0.0, 84.5, 0.0), 22.35],
	REACTOR: [Vector3(0.0, 25.25, -6.5), 16.4],
}
## Rows of warning lights on a circle: [middle, radius, count, angle of the first (degrees)].
const WARNING: Dictionary[String, Array] = {
	TOWER: [[Vector3(0.0, 88.3, 0.0), 24.8, 12, 15.0], [Vector3(0.0, 52.3, 0.0), 22.8, 8, 22.5]],
	REACTOR: [[Vector3(0.0, 29.5, -6.5), 16.0, 8, 22.5], [Vector3(0.0, 44.9, -6.5), 0.0, 1, 0.0]],
}
## Dots per metre of a ring; size of a dot close by (m).
const PER_METRE := 0.7
const RING_DOT := 0.35
const WARNING_DOT := 0.9
## Size per metre of distance: a warning light stays larger than a dot of the ring.
const RING_GROWTH := 0.0042
const WARNING_GROWTH := 0.0075
## They go out just before the longest view ends (m).
const FADE := Vector2(2100.0, 2600.0)
const STRENGTH := 1.6


## Shows the lights of the works among [param placed] anew; the server needs none.
static func refresh(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server:
		return
	var rings: Array[Array] = []
	var warning: Array[Array] = []
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if RINGS.has(key):
			rings.append_array(ring_dots(key, p.transform))
			warning.append_array(warning_dots(key, p.transform))
	if rings.is_empty():
		return
	var view := Node3D.new()
	view.name = NAME
	view.add_child(_dots(rings, RING_GROWTH))
	view.add_child(_dots(warning, WARNING_GROWTH))
	life.add_child(view)


## The ring of [param key] standing at [param at] as [place, colour with the size as alpha].
static func ring_dots(key: String, at: Transform3D) -> Array[Array]:
	var ring := RINGS[key]
	var count := ceili(TAU * float(ring[1]) * PER_METRE)
	return _circle(at, [ring[0], ring[1], count, 0.0], Color(NeonPalette.NEON_CYAN, RING_DOT))


static func warning_dots(key: String, at: Transform3D) -> Array[Array]:
	var out: Array[Array] = []
	for row: Array in WARNING[key]:
		out.append_array(_circle(at, row, Color(1.0, 0.08, 0.05, WARNING_DOT)))
	return out


## Warning lights at the places of [param dots], for whoever moves them.
static func warning_node(dots: Array[Array]) -> MultiMeshInstance3D:
	return _dots(dots, WARNING_GROWTH)


static func _circle(at: Transform3D, row: Array, color: Color) -> Array[Array]:
	var out: Array[Array] = []
	for i: int in int(row[2]):
		var angle := deg_to_rad(float(row[3])) + TAU * i / int(row[2])
		var side := Vector3(cos(angle), 0.0, sin(angle)) * float(row[1])
		out.append([at * ((row[0] as Vector3) + side), color])
	return out


static func _dots(all: Array[Array], growth: float) -> MultiMeshInstance3D:
	var node := AirfieldView.dots_node(all)
	var mat := (node.multimesh.mesh as QuadMesh).material as ShaderMaterial
	mat.set_shader_parameter(&"per_metre", growth)
	mat.set_shader_parameter(&"fade", FADE)
	mat.set_shader_parameter(&"strength", STRENGTH)
	return node
