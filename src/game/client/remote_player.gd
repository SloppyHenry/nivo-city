class_name RemotePlayer
extends Node3D
## Die Figur eines Mitspielers mit Namensschild: zu Fuß ein [CitizenBody] (G2 ersetzt ihn),
## im Auto ein Auto. Höhe und Neigung rechnet jeder Rechner aus seiner Karte ([CarPose]).

## Höhe des Namensschilds über dem Boden in m.
const TAG_HEIGHT := 2.3

var buffer := PoseBuffer.new()
var body: CitizenBody
var tag := Label3D.new()
## Wie [enum PlayerModeSwitch.Mode]; kommt mit `mitspieler`.
var mode: int = PlayerModeSwitch.Mode.FUSS
## Erst beim ersten Einsteigen gebaut.
var car: MeshInstance3D

var _color: Color


## [param player_id] bestimmt das Aussehen, damit alle dieselbe Figur sehen.
func setup(player_id: String, display_name: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = player_id.hash()
	_color = VehicleParts.random_color(rng)
	rng.seed = player_id.hash()
	body = CitizenBody.new()
	body.setup(CitizenProfileGenerator.generate(rng))
	add_child(body)
	tag.text = display_name
	tag.position.y = TAG_HEIGHT
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font = UiFonts.mono()
	tag.font_size = 32
	tag.pixel_size = 0.012
	tag.outline_size = 10
	tag.modulate = NeonPalette.NEON_CYAN
	tag.outline_modulate = NeonPalette.NIGHT_SKY
	tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(tag)
	visible = false


## Zur Zeit [param time] an die geglättete Lage stellen; [param road] gibt dem Auto Höhe
## und Neigung.
func advance(time: float, delta: float, road: RoadHeight = null) -> void:
	var pose := buffer.sample(time)
	if pose.is_empty():
		return
	var driving := mode == PlayerModeSwitch.Mode.AUTO
	# Nach dem Einsteigen oder Erscheinen gibt es keine Bezugshöhe: oberste Fläche.
	var near := position.y if visible and car != null and car.visible else INF
	_show_car(driving)
	var at: Vector2 = pose["pos"]
	var yaw := float(pose["yaw"])
	var before := position
	position = Vector3(at.x, 0.0, at.y)
	rotation = Vector3(0.0, yaw, 0.0)
	if driving and road != null:
		var tilt := CarPose.solve(road, at, yaw, near)
		position.y = tilt.x
		rotation = Vector3(tilt.y, yaw, tilt.z)
	var moved := position.distance_to(before) if visible else 0.0
	visible = true
	if not driving:
		body.animate(delta, moved, moved > 0.001)


func _show_car(driving: bool) -> void:
	if driving and car == null:
		car = MeshInstance3D.new()
		car.mesh = CharacterMesh.build(VehicleParts.build(_color))
		car.visible = false
		add_child(car)
	body.visible = not driving
	if car != null:
		car.visible = driving
