class_name RemotePlayer
extends Node3D
## Die Figur eines Mitspielers: sein [Avatar] mit Namensschild.

## Höhe des Namensschilds über dem Boden in m.
const TAG_HEIGHT := 2.3

var buffer := PoseBuffer.new()
var body: Avatar
var tag := Label3D.new()
var _profile: Dictionary = {}


## Ohne [param profile] bestimmt [param player_id] das Aussehen, damit alle dasselbe sehen.
func setup(player_id: String, display_name: String, profile: Dictionary = {}) -> void:
	body = Avatar.new()
	add_child(body)
	show_profile(profile if not profile.is_empty() else AvatarProfile.fallback(player_id))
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


## Zieht die Figur nach [param profile] an.
func show_profile(profile: Dictionary) -> void:
	if profile == _profile:
		return
	_profile = profile.duplicate(true)
	body.apply(AvatarProfile.config(profile))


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
	body.motion.move(moved / delta if delta > 0.0 and moved > 0.001 else 0.0)
