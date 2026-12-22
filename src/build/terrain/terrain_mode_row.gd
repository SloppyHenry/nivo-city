class_name TerrainModeRow
extends HBoxContainer
## Brush mode choice as a row of icon buttons (instead of a dropdown). A name label on the
## left shows the chosen brush, or the one under the mouse or gamepad focus (no hover on a
## Steam Deck); [signal hint_changed] carries its description for the status line.
## Shift + 1–9, 0, ß and ´ (physical position) choose the modes in this order; plain digits
## choose the tool of the rail.

signal mode_picked(mode: int)
signal hint_changed(text: String)

const KEYS: Array[Key] = [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL
]
const KEY_NAMES: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "ß", "´"]
const TIPS: Array[String] = [
	"Gelände anheben, solange die Maustaste gehalten wird",
	"Gelände absenken, solange die Maustaste gehalten wird",
	"Glätten: wirkt passend zur Pinselgröße",
	"Ebnen auf die Höhe am Startpunkt (weich)",
	"Fluss oder See malen",
	"Wasser entfernen",
	"Bodenart malen",
	"Startpunkt anklicken und ziehen: die Höhe des Startpunkts wird übernommen",
	"Hang: vom Startpunkt zum Endpunkt ziehen, dazwischen gleichmäßiges Gefälle in Pinselbreite",
	"Plateau: hebt bis zur Höhe am Startpunkt an, senkt nie, weicher Rand",
	"Rauschen: natürliche Unebenheit (Muster bleibt im selben Strich gleich)",
	"Erosion: Wasser gräbt Rinnen, steile Kanten rutschen ab",
]
const SIDE := Vector2(14.0, 14.0)
const NAME_WIDTH := 34.0

var mode := 0
var _name: Label
var _refocus := -1


func _ready() -> void:
	add_theme_constant_override("separation", 1)
	_name = NeonGlassStyle.lbl(self, "", 5, NeonPalette.UI_TEXT, true)
	_name.custom_minimum_size.x = NAME_WIDTH
	_name.name = "Name"
	_build()


## Name shown in the label: the chosen brush, or [param i] while it has focus or hover.
func shown_name() -> String:
	return _name.text if _name != null else ""


## Mode index for physical key [param key]; -1 if it is none of the mode keys.
static func mode_for_key(key: Key) -> int:
	return KEYS.find(key)


func select(i: int) -> void:
	mode = clampi(i, 0, TerrainBrush.NAMES.size() - 1)
	if is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		_refocus = mode if owner != null and is_ancestor_of(owner) else -1
		_build.call_deferred()


func _build() -> void:
	for c: Node in get_children():
		if c != _name:
			remove_child(c)
			c.queue_free()
	for i: int in TerrainBrush.NAMES.size():
		var tip := "%s (Umschalt+%s)\n%s" % [TerrainBrush.NAMES[i], KEY_NAMES[i], TIPS[i]]
		var b := NeonGlassStyle.icon_tool_btn(
			&"terrain", tip, i == mode, NeonPalette.UI_TEXT_DIM, _pick.bind(i), SIDE
		)
		for c: Node in b.get_children():
			if c is NeonVectorIcon:
				b.remove_child(c)
				c.queue_free()
		var col := NeonPalette.UI_TEXT if i == mode else NeonMenuStyle.heading_color
		var ic := TerrainToolIcon.new(i, col)
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(ic)
		b.name = "Modus%d" % i
		b.focus_entered.connect(_hint.bind(i))
		b.mouse_entered.connect(_hint.bind(i))
		b.focus_exited.connect(_hint.bind(-1))
		b.mouse_exited.connect(_hint.bind(-1))
		add_child(b)
	_hint(-1)
	if _refocus >= 0:
		var b := get_node("Modus%d" % _refocus) as Button
		b.focus_mode = Control.FOCUS_ALL
		b.grab_focus()
		_refocus = -1


## Shows brush [param i] in the name label (-1: the chosen one) and sends its description.
func _hint(i: int) -> void:
	var at := mode if i < 0 else i
	_name.text = TerrainBrush.NAMES[at]
	_name.add_theme_color_override(
		"font_color", NeonPalette.UI_TEXT if at == mode else NeonMenuStyle.heading_color
	)
	hint_changed.emit("" if i < 0 else TIPS[i])


func _pick(i: int) -> void:
	select(i)
	mode_picked.emit(i)
