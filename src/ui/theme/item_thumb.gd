class_name ItemThumb
extends Control
## Thumbnails for inventory items, hotbar slots, shop goods and vehicles: the rendered picture
## of the thing if there is one, otherwise simple neon art.
## Uses exclusively [NeonPalette] colors so every item matches Nivo City's look.

const IMAGES := "res://assets/textures/item_thumbs/%s.png"
const CATEGORIES: Dictionary[String, String] = {
	"kleidung": "fashion",
	"friseur": "fashion",
	"essen": "food",
	"trinken": "drink",
	"pflege": "care",
	"heilen": "care",
	"lesen": "leisure",
}
## All records share one picture.
const VINYL_IMAGE := "schallplatte"

static var _images: Dictionary = {}

var item_id := ""
var item_kind := ""


func _init(id: String = "", kind: String = "", side: float = 24.0) -> void:
	item_id = id
	item_kind = kind
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func set_item(id: String, kind: String = "") -> void:
	item_id = id
	item_kind = kind
	queue_redraw()


## Picture of item, garment or vehicle [param id]; null if there is none.
static func image_of(id: String) -> Texture2D:
	var file := VINYL_IMAGE if id.begins_with("platte_") else id
	if not _images.has(file):
		var path := IMAGES % file
		var found := not file.is_empty() and ResourceLoader.exists(path)
		_images[file] = load(path) if found else null
	return _images[file] as Texture2D


## Category of [param id]; [param art] is its kind in a shop or its use in the inventory.
static func category_of(id: String, art: String = "") -> String:
	if CATEGORIES.has(art):
		return CATEGORIES[art]
	if art == "platte" or id.begins_with("platte_"):
		return "vinyl"
	if id in ["pommes", "currywurst", "ramen", "gyoza", "brot", "apfel", "schokoriegel"]:
		return "food"
	if id in ["eistee", "wasser", "limo", "pfandflasche", "bier", "cocktail"]:
		return "drink"
	if id in ["tierfutter", "leckerli", "leine"]:
		return "pet"
	if id == "paket":
		return "quest"
	if id == "gutschein":
		return "premium"
	return "gear"


static func category_color(cat: String) -> Color:
	match cat:
		"food":
			return NeonPalette.NEON_GREEN
		"drink":
			return NeonPalette.NEON_CYAN
		"quest":
			return NeonPalette.NEON_PINK
		"premium":
			return NeonPalette.NEON_YELLOW
		"fashion":
			return NeonPalette.NEON_VIOLET
		"pet":
			return NeonPalette.SIGNAL_GREEN
		"vinyl":
			return NeonPalette.NEON_ORANGE
		"care":
			return NeonPalette.SNOW
		"leisure":
			return NeonPalette.NEON_ORANGE
		_:
			return NeonPalette.SCHEME_VIOLET_COOL


## Its name for the player.
static func category_label(cat: String) -> String:
	match cat:
		"food":
			return "Essen"
		"drink":
			return "Getränk"
		"quest":
			return "Auftrag"
		"premium":
			return "Wertvoll"
		"fashion":
			return "Mode & Stil"
		"pet":
			return "Tierbedarf"
		"vinyl":
			return "Vinyl-LP"
		"care":
			return "Pflege"
		"leisure":
			return "Freizeit"
		_:
			return "Alltag"


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 2.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	var cat := category_of(item_id, item_kind)
	var accent := category_color(cat)
	draw_circle(o + Vector2(s, s) * 0.5, s * 0.44, Color(accent, 0.14))
	var image := image_of(item_id)
	if image != null:
		draw_texture_rect(image, Rect2(o, Vector2(s, s)), false)
		return
	match item_id:
		"currywurst":
			_r(o, s, Vector4(0.14, 0.56, 0.72, 0.22), NeonPalette.MOON)
			_r(o, s, Vector4(0.2, 0.38, 0.6, 0.2), NeonPalette.NEON_ORANGE)
			_ln(o, s, Vector4(0.24, 0.42, 0.76, 0.42), NeonPalette.NEON_YELLOW, 2.0)
		"pommes":
			for x: float in [0.3, 0.44, 0.58]:
				_r(o, s, Vector4(x, 0.16, 0.1, 0.36), NeonPalette.NEON_YELLOW)
			_poly(
				o,
				s,
				[[0.24, 0.44], [0.76, 0.44], [0.68, 0.84], [0.32, 0.84]],
				NeonPalette.NEON_PINK
			)
		"ramen":
			draw_arc(
				o + Vector2(s, s) * 0.5,
				s * 0.34,
				0.0,
				PI,
				16,
				NeonPalette.NEON_CYAN,
				s * 0.18,
				true
			)
			_ln(o, s, Vector4(0.2, 0.48, 0.8, 0.48), NeonPalette.NEON_ORANGE, maxf(2.0, s * 0.1))
			draw_circle(o + Vector2(s * 0.4, s * 0.46), s * 0.08, NeonPalette.MOON)
			_ln(o, s, Vector4(0.32, 0.2, 0.78, 0.4), NeonPalette.WINDOW_WARM, 1.4)
		"gyoza", "brot":
			draw_circle(o + Vector2(s * 0.5, s * 0.55), s * 0.28, NeonPalette.WINDOW_WARM)
			_r(o, s, Vector4(0.2, 0.52, 0.6, 0.26), NeonPalette.WINDOW_WARM)
			for x: float in [0.36, 0.5, 0.64]:
				_ln(o, s, Vector4(x, 0.38, x - 0.06, 0.56), NeonPalette.CITY_SKYGLOW, 1.4)
		"apfel":
			draw_circle(o + Vector2(s * 0.44, s * 0.58), s * 0.22, NeonPalette.SIGNAL_RED)
			draw_circle(o + Vector2(s * 0.58, s * 0.58), s * 0.22, NeonPalette.SIGNAL_RED)
			_ln(o, s, Vector4(0.5, 0.36, 0.6, 0.2), NeonPalette.NEON_GREEN, 1.6)
		"schokoriegel":
			_r(o, s, Vector4(0.16, 0.34, 0.68, 0.34), NeonPalette.CITY_SKYGLOW)
			_r(o, s, Vector4(0.54, 0.34, 0.3, 0.34), NeonPalette.NEON_VIOLET)
			_rb(o, s, Vector4(0.16, 0.34, 0.68, 0.34), NeonPalette.WINDOW_WARM)
		"eistee", "wasser", "limo", "pfandflasche":
			var col := NeonPalette.NEON_PINK if item_id == "limo" else accent
			_r(o, s, Vector4(0.4, 0.14, 0.2, 0.12), NeonPalette.MOON)
			_r(o, s, Vector4(0.3, 0.26, 0.4, 0.58), Color(col, 0.38))
			_rb(o, s, Vector4(0.3, 0.26, 0.4, 0.58), col)
			_r(o, s, Vector4(0.34, 0.44, 0.32, 0.18), col)
		"bier":
			_r(o, s, Vector4(0.26, 0.28, 0.4, 0.54), NeonPalette.WINDOW_WARM)
			_r(o, s, Vector4(0.22, 0.18, 0.48, 0.16), NeonPalette.MOON)
			_rb(o, s, Vector4(0.66, 0.4, 0.16, 0.26), NeonPalette.WINDOW_WARM)
		"cocktail":
			_ln(o, s, Vector4(0.2, 0.26, 0.5, 0.56), NeonPalette.NEON_PINK, maxf(2.0, s * 0.09))
			_ln(o, s, Vector4(0.8, 0.26, 0.5, 0.56), NeonPalette.NEON_PINK, maxf(2.0, s * 0.09))
			_ln(o, s, Vector4(0.24, 0.32, 0.76, 0.32), NeonPalette.NEON_ORANGE, maxf(2.0, s * 0.1))
			_ln(o, s, Vector4(0.5, 0.56, 0.5, 0.82), NeonPalette.MOON, 1.6)
			_ln(o, s, Vector4(0.34, 0.82, 0.66, 0.82), NeonPalette.MOON, 1.6)
		"paket":
			_r(o, s, Vector4(0.2, 0.26, 0.6, 0.52), NeonPalette.WINDOW_WARM)
			_ln(o, s, Vector4(0.5, 0.26, 0.5, 0.78), NeonPalette.NEON_CYAN, maxf(1.8, s * 0.09))
			_ln(o, s, Vector4(0.2, 0.46, 0.8, 0.46), NeonPalette.CITY_SKYGLOW, 1.2)
		"werkzeug":
			_rb(o, s, Vector4(0.34, 0.22, 0.32, 0.16), NeonPalette.SCHEME_VIOLET_COOL)
			_r(o, s, Vector4(0.18, 0.36, 0.64, 0.42), NeonPalette.AMBIENT)
			_rb(o, s, Vector4(0.18, 0.36, 0.64, 0.42), NeonPalette.NEON_CYAN)
			_r(o, s, Vector4(0.44, 0.5, 0.12, 0.12), NeonPalette.NEON_YELLOW)
		"gutschein":
			_r(o, s, Vector4(0.14, 0.28, 0.72, 0.44), NeonPalette.FOG)
			_rb(o, s, Vector4(0.14, 0.28, 0.72, 0.44), NeonPalette.NEON_YELLOW)
			draw_circle(o + Vector2(s * 0.6, s * 0.5), s * 0.12, NeonPalette.NEON_YELLOW)
		"tierfutter", "leckerli":
			_r(o, s, Vector4(0.24, 0.22, 0.52, 0.58), NeonPalette.MEADOW)
			_rb(o, s, Vector4(0.24, 0.22, 0.52, 0.58), NeonPalette.NEON_GREEN)
			draw_circle(o + Vector2(s * 0.5, s * 0.58), s * 0.1, NeonPalette.NEON_GREEN)
			for dx: float in [-0.1, 0.0, 0.1]:
				draw_circle(o + Vector2(s * (0.5 + dx), s * 0.42), s * 0.04, NeonPalette.NEON_GREEN)
		"leine":
			draw_arc(
				o + Vector2(s * 0.36, s * 0.38),
				s * 0.16,
				0.0,
				TAU,
				16,
				NeonPalette.NEON_PINK,
				2.0,
				true
			)
			_ln(o, s, Vector4(0.48, 0.5, 0.76, 0.76), NeonPalette.NEON_PINK, 2.0)
			draw_circle(o + Vector2(s * 0.78, s * 0.78), s * 0.07, NeonPalette.NEON_YELLOW)
		_:
			_draw_by_category(o, s, cat, accent)


func _draw_by_category(o: Vector2, s: float, cat: String, accent: Color) -> void:
	if cat == "vinyl":
		draw_circle(o + Vector2(s, s) * 0.5, s * 0.36, NeonPalette.NIGHT_SKY)
		draw_arc(o + Vector2(s, s) * 0.5, s * 0.36, 0.0, TAU, 20, accent, 1.5, true)
		draw_circle(o + Vector2(s, s) * 0.5, s * 0.12, accent)
		return
	if cat == "fashion":
		var pts := [
			[0.28, 0.22],
			[0.72, 0.22],
			[0.84, 0.42],
			[0.7, 0.48],
			[0.7, 0.82],
			[0.3, 0.82],
			[0.3, 0.48],
			[0.16, 0.42],
		]
		_poly(o, s, pts, Color(accent, 0.72))
		return
	_r(o, s, Vector4(0.22, 0.22, 0.56, 0.56), Color(accent, 0.28))
	_rb(o, s, Vector4(0.22, 0.22, 0.56, 0.56), accent)


func _r(o: Vector2, s: float, b: Vector4, col: Color) -> void:
	draw_rect(Rect2(o + Vector2(b.x, b.y) * s, Vector2(b.z, b.w) * s), col)


func _rb(o: Vector2, s: float, b: Vector4, col: Color) -> void:
	draw_rect(Rect2(o + Vector2(b.x, b.y) * s, Vector2(b.z, b.w) * s), col, false, 1.4, true)


func _ln(o: Vector2, s: float, seg: Vector4, col: Color, w: float) -> void:
	draw_line(o + Vector2(seg.x, seg.y) * s, o + Vector2(seg.z, seg.w) * s, col, w, true)


func _poly(o: Vector2, s: float, pts: Array, col: Color) -> void:
	var arr := PackedVector2Array()
	for p: Array in pts:
		arr.append(o + Vector2(float(p[0]), float(p[1])) * s)
	draw_colored_polygon(arr, col)
