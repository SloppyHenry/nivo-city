class_name AppTab
extends VBoxContainer
## "Handy-App" tab: two QR codes. "Laden" leads to the NivOS download page (iPhones to the
## App Store, Android phones to their download); "Koppeln" signs the app straight into the
## running local game ([HandyHost]) and the app keeps it as a session.

## Download page; it picks the store by the phone's system.
const PAGE := "https://www.nivo-game.de/app"
## Pixels per QR module and light border in modules (the scanner needs 4).
const MODULE_PX := 2
const QUIET := 4
const NO_GAME := "Im laufenden Spiel erscheint hier der Code, mit dem sich die App direkt anmeldet."
const PAIR_HINT := "In NivOS „Code scannen“ wählen. Wer diesen Code hat, spielt als du: nicht teilen."

var _pair_code: TextureRect
var _pair_text: Label
var _renew: Button
var _shown_link: String = ""


## Builds both codes; the pairing one follows the game ([method _process]).
func _ready() -> void:
	add_theme_constant_override("separation", 16)
	var intro := Label.new()
	intro.text = "NivOS, die Handy-App zu Nivo City: Codes mit der Handykamera scannen."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	var download := _column(row, "1. App laden")
	var code := _code_rect()
	code.texture = ImageTexture.create_from_image(image(PAGE))
	download.add_child(code)
	download.add_child(_dim(PAGE))
	var pair := _column(row, "2. Mit diesem Spiel koppeln")
	_pair_code = _code_rect()
	pair.add_child(_pair_code)
	_pair_text = _dim("")
	_pair_text.custom_minimum_size.x = 260
	_pair_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pair.add_child(_pair_text)
	_renew = Button.new()
	_renew.text = "Neuen Code erzeugen (alte Handys abmelden)"
	_renew.pressed.connect(_on_renew)
	pair.add_child(_renew)
	_refresh()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_refresh()


func _refresh() -> void:
	var host := HandyHost.active
	var link := "" if host == null else host.pairing_link()
	_renew.visible = host != null
	if link.is_empty():
		_pair_code.texture = null
		_pair_text.text = NO_GAME if host == null or host.problem.is_empty() else host.problem
		_shown_link = ""
		return
	if link != _shown_link:
		_shown_link = link
		_pair_code.texture = ImageTexture.create_from_image(image(link))
	var count := host.phone_count()
	_pair_text.text = PAIR_HINT + ("\nVerbunden: %d Handy(s)" % count if count > 0 else "")


func _on_renew() -> void:
	if HandyHost.active != null:
		HandyHost.active.new_pairing()
		_refresh()


func _column(parent: Control, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var head := Label.new()
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	parent.add_child(col)
	return col


func _code_rect() -> TextureRect:
	var r := TextureRect.new()
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return r


func _dim(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	return l


## The tab has no settings: no first control.
func first_focus() -> Control:
	return null


## QR image of [param text]: dark modules on light ground with the quiet border.
static func image(text: String, module_px: int = MODULE_PX, quiet: int = QUIET) -> Image:
	var grid: PackedByteArray = QrCodeNative.modules(text)
	var side := int(sqrt(float(grid.size())))
	var px := (side + quiet * 2) * module_px
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	img.fill(NeonPalette.UI_TEXT)
	for i: int in grid.size():
		if grid[i] == 1:
			var x := (i % side + quiet) * module_px
			var y := (i / side + quiet) * module_px
			img.fill_rect(Rect2i(x, y, module_px, module_px), NeonPalette.NIGHT_SKY)
	return img
