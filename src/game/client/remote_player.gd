class_name RemotePlayer
extends Node3D
## Die Figur eines Mitspielers: [CitizenBody] (G2 ersetzt ihn) mit Namensschild.

## Höhe des Namensschilds über dem Boden in m.
const TAG_HEIGHT := 2.3

var buffer := PoseBuffer.new()
var body: CitizenBody
var tag := Label3D.new()


## [param player_id] bestimmt das Aussehen, damit alle dieselbe Figur sehen.
func setup(player_id: String, display_name: String) -> void:
	var rng := RandomNumberGenerator.new()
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


## Zur Zeit [param time] an die geglättete Lage stellen.
func advance(time: float, delta: float) -> void:
	var pose := buffer.sample(time)
	if pose.is_empty():
		return
	var at: Vector2 = pose["pos"]
	var before := position
	position = Vector3(at.x, 0.0, at.y)
	rotation.y = float(pose["yaw"])
	var moved := position.distance_to(before) if visible else 0.0
	visible = true
	body.animate(delta, moved, moved > 0.001)
