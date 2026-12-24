@tool
class_name UiIcon
extends Control
## The one icon set of the whole interface: HUD, menus, map editor, furnishing mode, workshop.
## All icons come from one drawing (`assets/textures/ui/icons.svg`): round lines of one width on
## a 24 x 24 grid, bodies with a soft fill. [member tint] colours them, callers pass a color
## from [NeonPalette]. A new icon is a new cell at the end of the drawing and of [constant IDS].

const SHEET := preload("res://assets/textures/ui/icons.svg")
const COLUMNS := 12
## Icons in the order of the drawing, row by row.
const IDS: Array[StringName] = [
	&"skyline",
	&"home",
	&"house",
	&"bank",
	&"coins",
	&"people",
	&"user",
	&"pin",
	&"map",
	&"globe",
	&"flag",
	&"road",
	&"district",
	&"terrain",
	&"water",
	&"tree",
	&"leaf",
	&"bus_stop",
	&"door",
	&"wall",
	&"half_wall",
	&"floor",
	&"sofa",
	&"picture",
	&"bulb",
	&"bag",
	&"orders",
	&"phone",
	&"folder",
	&"heart",
	&"heart_fill",
	&"cube",
	&"layers",
	&"new_game",
	&"sun",
	&"moon",
	&"cloud",
	&"rain",
	&"snow",
	&"battery",
	&"alert",
	&"info",
	&"sparkle",
	&"gear",
	&"chart",
	&"pause",
	&"play",
	&"ffwd",
	&"rotate",
	&"reset",
	&"move",
	&"search",
	&"zoom_in",
	&"zoom_out",
	&"cursor",
	&"trash",
	&"grid_all",
	&"undo",
	&"redo",
	&"save",
	&"check",
	&"close",
	&"plus",
	&"minus",
	&"menu",
	&"chevron_l",
	&"chevron_r",
	&"back",
	&"left",
	&"right",
	&"up",
	&"down",
	&"power",
	&"monitor",
	&"video",
	&"speaker",
	&"keyboard",
	&"pipette",
	&"top_view",
	&"paint",
	&"finish",
	&"vinyl",
	&"rim",
	&"tyre",
	&"size",
	&"spoiler",
	&"skirt",
	&"light",
	&"glow",
	&"tint",
	&"plate",
	&"bat",
	&"mot",
	&"drv",
	&"reku",
	&"charge",
	&"susp",
	&"height",
	&"brake",
	&"weight",
	&"avas",
	&"horn",
	&"car",
	&"ter_raise",
	&"ter_lower",
	&"ter_smooth",
	&"ter_level",
	&"ter_dry",
	&"ter_soil",
	&"ter_match",
	&"ter_slope",
	&"ter_plateau",
	&"ter_noise",
	&"ter_erode",
	&"chevron_d",
	&"subway",
]

static var _theme_icons: Dictionary[String, Texture2D] = {}

var icon_id: StringName = &"home"
var tint: Color = NeonPalette.NEON_CYAN:
	set(value):
		tint = value
		queue_redraw()


func _init(
	id: StringName = &"home", col: Color = NeonPalette.NEON_CYAN, side: float = 12.0
) -> void:
	icon_id = id
	tint = col
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func set_icon(id: StringName, col: Color) -> void:
	icon_id = id
	tint = col


func _draw() -> void:
	# Its own size, also when it fills a larger button.
	var side := minf(minf(size.x, size.y), custom_minimum_size.x)
	draw_on(self, icon_id, Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side)), tint)


static func has_icon(id: StringName) -> bool:
	return id in IDS


## Icon [param id] as a texture, for the `icon` of a [Button].
static func texture(id: StringName) -> AtlasTexture:
	var out := AtlasTexture.new()
	out.atlas = SHEET
	out.region = _cell(id)
	return out


## Icon [param id], [param side] pixels large, for the symbols of a [Theme].
static func theme_icon(id: StringName, side: int) -> Texture2D:
	var key := "%s:%d" % [id, side]
	if not _theme_icons.has(key):
		var out := ImageTexture.create_from_image(SHEET.get_image().get_region(Rect2i(_cell(id))))
		out.set_size_override(Vector2i(side, side))
		_theme_icons[key] = out
	return _theme_icons[key]


static func _cell(id: StringName) -> Rect2:
	var at := maxi(IDS.find(id), 0)
	var cell := float(SHEET.get_width()) / COLUMNS
	return Rect2(Vector2(at % COLUMNS, at / COLUMNS) * cell, Vector2(cell, cell))


## Draws icon [param id] onto [param item] in the square [param rect].
static func draw_on(item: CanvasItem, id: StringName, rect: Rect2, color: Color) -> void:
	if not has_icon(id):
		push_error("UiIcon: no icon called '%s'" % id)
		return
	item.draw_texture_rect_region(SHEET, rect, _cell(id), color)
