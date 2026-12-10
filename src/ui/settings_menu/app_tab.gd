class_name AppTab
extends VBoxContainer
## "Handy-App" tab: a QR code that leads to the NivOS download page. The page sends
## iPhones to the App Store and Android phones to their download.

## Download page; it picks the store by the phone's system.
const PAGE := "https://www.nivo-game.de/app"
## Pixels per QR module and light border in modules (the scanner needs 4).
const MODULE_PX := 8
const QUIET := 4


## Builds the text, the QR code and the address below it.
func _ready() -> void:
	add_theme_constant_override("separation", 16)
	var intro := Label.new()
	intro.text = "NivOS, die Handy-App zu Nivo City: Code mit der Handykamera scannen."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	var code := TextureRect.new()
	code.texture = ImageTexture.create_from_image(image(PAGE))
	code.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	code.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(code)
	var link := Label.new()
	link.text = PAGE
	link.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	link.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	add_child(link)


## The tab has no settings: no first control.
func first_focus() -> Control:
	return null


## QR image of [param text]: dark modules on light ground with the quiet border.
static func image(text: String) -> Image:
	var grid: PackedByteArray = QrCodeNative.modules(text)
	var side := int(sqrt(float(grid.size())))
	var px := (side + QUIET * 2) * MODULE_PX
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	img.fill(NeonPalette.UI_TEXT)
	for i: int in grid.size():
		if grid[i] == 1:
			var x := (i % side + QUIET) * MODULE_PX
			var y := (i / side + QUIET) * MODULE_PX
			img.fill_rect(Rect2i(x, y, MODULE_PX, MODULE_PX), NeonPalette.NIGHT_SKY)
	return img
