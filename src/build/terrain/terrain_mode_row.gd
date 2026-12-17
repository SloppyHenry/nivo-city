class_name TerrainModeRow
extends HFlowContainer
## Brush mode choice as a row of icon buttons with tooltip (instead of a dropdown).
## Keys 1–9, 0, ß and ´ (physical position) choose the modes in this order.

signal mode_picked(mode: int)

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
const SIDE := Vector2(16.0, 15.0)

var mode := 0


func _ready() -> void:
	add_theme_constant_override("h_separation", 2)
	add_theme_constant_override("v_separation", 2)
	_build()


## Mode index for physical key [param key]; -1 if it is none of the mode keys.
static func mode_for_key(key: Key) -> int:
	return KEYS.find(key)


func select(i: int) -> void:
	mode = clampi(i, 0, TerrainBrush.NAMES.size() - 1)
	if is_inside_tree():
		_build.call_deferred()


func _build() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for i: int in TerrainBrush.NAMES.size():
		var tip := "%s (Taste %s)\n%s" % [TerrainBrush.NAMES[i], KEY_NAMES[i], TIPS[i]]
		var b := NeonGlassStyle.icon_tool_btn(
			&"terrain", tip, i == mode, NeonPalette.UI_TEXT_DIM, _pick.bind(i), SIDE
		)
		for c: Node in b.get_children():
			if c is NeonVectorIcon:
				b.remove_child(c)
				c.queue_free()
		var col := NeonPalette.UI_TEXT if i == mode else NeonPalette.NEON_CYAN
		var ic := TerrainToolIcon.new(i, col)
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(ic)
		b.name = "Modus%d" % i
		add_child(b)


func _pick(i: int) -> void:
	select(i)
	mode_picked.emit(i)
