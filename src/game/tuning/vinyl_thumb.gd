class_name VinylThumb
extends TextureRect
## Small picture of a vinyl in its own colours, straight from the atlas ([CarVinyl]).

const SHADER: Shader = preload("res://assets/shaders/vinyl_thumb.gdshader")
const MARGIN := 2.0


## The picture of motif [param id] for a tile of size [param tile]; null for "", numbers and the
## patterns that only the car's shader draws.
static func of(id: String, tile: Vector2) -> VinylThumb:
	var m := VinylList.motif(id)
	var part := Rect2()
	if m.has("feld"):
		var at := VinylList.corner(int(m["feld"]))
		part = Rect2(at.x, at.y, 192.0, 32.0)
		if bool(m.get("oben", true)):
			part = Rect2(at.x, at.y + 32.0, 192.0, 72.0)
	elif m.has("schrift"):
		var r: Array = m["schrift"]
		part = Rect2(r[0], r[1], r[2], r[3])
	else:
		return null
	var out := VinylThumb.new()
	out.texture = CarVinyl.atlas()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var room := tile - Vector2(MARGIN, MARGIN) * 2.0
	var scale := minf(room.x / part.size.x, room.y / part.size.y)
	out.size = part.size * scale
	out.position = (tile - out.size) * 0.5
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(
		&"teil", Vector4(part.position.x, part.position.y, part.size.x, part.size.y)
	)
	var colours := PackedColorArray()
	var own: Array = m["farben"]
	for i: int in 3:
		colours.append(Color(str(own[mini(i, own.size() - 1)])))
	mat.set_shader_parameter(&"farben", colours)
	out.material = mat
	return out
