class_name TintedTile
extends RefCounted
## Grey tiles (cloth, wood …) that take the colour of the furniture they lie on. The material is
## called `vx_<colour>__<tile>` (see tools/dev/surfaces.py); colour zones know it as `vx_<colour>`.

const SEPARATOR := "__"
## Brightness of the tiles (sRGB). Colours are divided by it, so that a tile shows the same
## colour as a plain surface, and white stays white. As in tools/dev/surfaces.py.
const MEAN := Color(0.8, 0.8, 0.8)
## Tiles with a ground of their own: the paint between the rust, the sheet around the holes.
const GROUNDS: Dictionary[String, Color] = {
	"moebel_rost": Color(0.7216, 0.6902, 0.6039),
	"moebel_lochblech": Color(1.0, 1.0, 1.0),
}


## Whether [param mat] is a grey tile in a colour of its own.
static func is_tinted(mat: Material) -> bool:
	return SurfaceRelief.is_tiled(mat) and mat.resource_name.contains(SEPARATOR)


## Name of [param mat] without its tile, as colour zones know it.
static func plain_name(mat: Material) -> String:
	return mat.resource_name.get_slice(SEPARATOR, 0)


## The albedo that lets [param mat] appear in [param color]; above 1 for light colours.
static func albedo_for(mat: Material, color: Color) -> Color:
	return _over(color, _ground(mat)) if is_tinted(mat) else color


## The colour in which [param mat] appears: opposite of [method albedo_for].
static func color_of(mat: StandardMaterial3D) -> Color:
	if not is_tinted(mat):
		return mat.albedo_color
	var lin := mat.albedo_color.srgb_to_linear() * _ground(mat).srgb_to_linear()
	return Color(lin, mat.albedo_color.a).linear_to_srgb()


## [param mat] with its colour taken from the vertices (sRGB), so that all shades of a tile
## are drawn at once.
static func by_vertex(mat: StandardMaterial3D) -> StandardMaterial3D:
	var out := mat.duplicate() as StandardMaterial3D
	out.resource_name = mat.resource_name.get_slice(SEPARATOR, 1)
	out.albedo_color = albedo_for(mat, Color.WHITE)
	out.vertex_color_use_as_albedo = true
	out.vertex_color_is_srgb = true
	return out


static func _ground(mat: Material) -> Color:
	return GROUNDS.get(mat.resource_name.get_slice(SEPARATOR, 1), MEAN)


static func _over(color: Color, ground: Color) -> Color:
	var lin := color.srgb_to_linear() / ground.srgb_to_linear()
	return Color(lin, color.a).linear_to_srgb()
