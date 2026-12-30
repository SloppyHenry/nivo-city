class_name SiteLights
extends RefCounted
## Building sites at night: warm light of the flood lights and of the lamp at the site office from
## the street lamps' [LightBudget] ([KitLamps]), amber warning lamps on fences and barriers as
## blinking dots of [AirfieldView]'s kind (one draw call for the whole city, no real light).

const NAME := "Baustellenlichter"
## Real lights: place in the model (m), some way in front of the lamp, so the ground gets the light.
const LAMPS: Dictionary[String, Vector3] = {
	"baustelle/baustrahler": Vector3(0.0, 2.0, -2.2),
	"baustelle/container_buero": Vector3(1.45, 2.2, -1.6),
}
## Brighter than a street lamp: colours above 1 raise the energy all lamps of the budget share
## ([constant LightBudget.LIGHT_ENERGY]).
const POWER: Dictionary[String, float] = {
	"baustelle/baustrahler": 1.8, "baustelle/container_buero": 1.4
}
## Warning lamps: place in the model (m).
const WARNING: Dictionary[String, Vector3] = {
	"baustelle/bauzaun_leuchte": Vector3(0.0, 2.2, -0.01),
	"baustelle/absperrbake": Vector3(0.73, 0.95, 0.0),
}
## Size of a dot close by (m), its growth per metre of distance, and where the dots go out (m).
const DOT := 0.28
const GROWTH := 0.004
const FADE := Vector2(250.0, 400.0)
const STRENGTH := 1.4
## Time from one flash to the next (s).
const BLINK := 1.2


## Places of the real lights among [param placed].
static func lamps(placed: Array[GlbPlacement]) -> Array[Vector3]:
	return _places(placed, LAMPS)


## Their colours, in the order of [method lamps].
static func colors(placed: Array[GlbPlacement]) -> Array[Color]:
	var out: Array[Color] = []
	for p: GlbPlacement in placed:
		var key := p.group + "/" + p.model
		if LAMPS.has(key):
			var c := NeonPalette.LAMP_WARM * POWER[key]
			out.append(Color(c, 1.0))
	return out


static func warnings(placed: Array[GlbPlacement]) -> Array[Vector3]:
	return _places(placed, WARNING)


static func _places(
	placed: Array[GlbPlacement], table: Dictionary[String, Vector3]
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: GlbPlacement in placed:
		var key := p.group + "/" + p.model
		if table.has(key):
			out.append(p.transform * table[key])
	return out


## Shows the warning lamps among [param placed] anew; the server needs none.
static func refresh(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server:
		return
	var dots: Array[Array] = []
	for at: Vector3 in warnings(placed):
		dots.append([at, Color(NeonPalette.LAMP_WARM, DOT)])
	if dots.is_empty():
		return
	var node := AirfieldView.dots_node(dots)
	node.name = NAME
	var mat := (node.multimesh.mesh as QuadMesh).material as ShaderMaterial
	mat.set_shader_parameter("per_metre", GROWTH)
	mat.set_shader_parameter("fade", FADE)
	mat.set_shader_parameter("strength", STRENGTH)
	mat.set_shader_parameter("blink", BLINK)
	life.add_child(node)
