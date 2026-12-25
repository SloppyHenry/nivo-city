class_name AirfieldView
extends Node3D
## Lights of an airport ([AirportModels]): edge lights of runways and taxiways as dots one sees
## from afar, lamps of masts and lanterns with real light near by, signs of waiting taxis. The
## models themselves are buildings of the city.

const NAME := "Flugfeld"
const SHADER := preload("res://assets/shaders/airfield_light.gdshader")
const MOD := AirportModels.MODULE
const LANTERN := "strasse/doppellaterne"
const TAXI := "fahrzeuge/car_city_taxi"
## Rows of lights in a module: [colour, size (m), x of the rows, z of the lights].
const EDGE := 0.7
const ROWS: Dictionary[String, Array] = {
	MOD + "landebahn_48m":
	[
		[NeonPalette.WINDOW_CREAM, EDGE, [-15.5, 15.5], [-18.0, -6.0, 6.0, 18.0]],
		[NeonPalette.WINDOW_CREAM, EDGE, [0.0], [-12.0, 12.0]],
	],
	MOD + "landebahn_schwelle":
	[
		[NeonPalette.WINDOW_CREAM, EDGE, [-15.5, 15.5], [-18.0, -6.0, 6.0, 18.0]],
		[NeonPalette.NEON_GREEN, EDGE, [-13.5, -9.0, -4.5, 0.0, 4.5, 9.0, 13.5], [23.4]],
	],
	MOD + "rollweg_24m": [[NeonPalette.NEON_CYAN, EDGE, [-9.1, 9.1], [-8.0, 0.0, 8.0]]],
	MOD + "rollweg_kreuzung": [[NeonPalette.NEON_CYAN, EDGE, [-11.0, 11.0], [-11.0, 11.0]]],
	MOD + "vorfeldmast": [[NeonPalette.WINDOW_WARM, 2.6, [0.0], [0.0]]],
	LANTERN: [[NeonPalette.WINDOW_WARM, 0.9, [0.0], [-1.65, 1.65]]],
}
## Height of the lights above the ground, 0.3 m unless listed (m).
const HEIGHTS := {MOD + "vorfeldmast": 17.6, LANTERN: 6.55}
## Real lights: [height, reach, energy, seen up to] in m.
const LAMPS := {MOD + "vorfeldmast": [15.0, 42.0, 1.3, 220.0], LANTERN: [5.6, 15.0, 0.7, 70.0]}


## Shows the lights of the airports among [param placed] anew; the server needs none.
static func refresh(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server:
		return
	var view := AirfieldView.new()
	view.name = NAME
	view._fill(placed, life.road.ground_at)
	if view.get_child_count() > 0:
		life.add_child(view)
	else:
		view.free()


## [param ground]: height at (x, z), as for the decks of the arena.
func _fill(placed: Array[GlbPlacement], ground: Callable) -> void:
	var places: Array[Transform3D] = []
	var colors: Array[Color] = []
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if not ROWS.has(key) and key != TAXI:
			continue
		var at := p.transform
		at.origin.y = float(ground.call(at.origin.x, at.origin.z))
		if key == TAXI:
			_add_sign(at)
			continue
		for row: Array in ROWS[key]:
			for x: float in row[2]:
				for z: float in row[3]:
					var light := at * Vector3(x, float(HEIGHTS.get(key, 0.3)), z)
					places.append(Transform3D(Basis.IDENTITY, light))
					colors.append(Color(_color(row[0]), row[1]))
		if LAMPS.has(key):
			_add_lamp(at, LAMPS[key])
	if not places.is_empty():
		_add_dots(places, colors)


## Taxiways are lit in blue, between the cyan and the violet of the city.
static func _color(color: Color) -> Color:
	if color == NeonPalette.NEON_CYAN:
		return color.lerp(NeonPalette.NEON_VIOLET, 0.45)
	return color


func _add_dots(places: Array[Transform3D], colors: Array[Color]) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	quad.material = mat
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = quad
	many.instance_count = places.size()
	for i: int in places.size():
		many.set_instance_transform(i, places[i])
		many.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = "Punkte"
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 8.0
	add_child(node)


func _add_lamp(at: Transform3D, lamp: Array) -> void:
	var light := OmniLight3D.new()
	light.position = at.origin + Vector3.UP * float(lamp[0])
	light.light_color = NeonPalette.WINDOW_WARM
	light.omni_range = lamp[1]
	light.light_energy = lamp[2]
	light.omni_attenuation = LightBudget.LIGHT_FALLOFF
	light.distance_fade_enabled = true
	light.distance_fade_begin = lamp[3]
	light.distance_fade_length = float(lamp[3]) * 0.3
	add_child(light)


func _add_sign(at: Transform3D) -> void:
	var node := Node3D.new()
	node.transform = at
	TaxiLook.dress(node, VehicleModels.model(TaxiLook.TYPE))
	add_child(node)
