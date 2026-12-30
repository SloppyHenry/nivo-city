class_name StoreDemo
extends Node
## Demonstration devices of the electronics shop: switched on they light up and show on a
## floating card what they can do. Local only.

const FLOAT := 0.35
const CARD_PIXEL := 0.0028
const RUN_S := 20.0
## A word for what a device does while it is tried, by parts of its id.
const WORDS: Dictionary = {
	"lautsprecher": "♪ Klangprobe läuft",
	"stereo": "♪ Klangprobe läuft",
	"kopfhoerer": "♪ Musik ganz nah am Ohr",
	"monitor": "Bildschirm: Testfilm läuft",
	"fernseher": "Bildschirm: Testfilm läuft",
	"laptop": "Rechner startet, bereit",
	"tower": "Rechner startet, Lüfter leise",
	"kamera": "Blitz bereit, Bild scharf",
	"taschenlampe": "Licht an",
	"powerbank": "Ladestand 100 %",
}

var _card: Label3D
var _lamp: OmniLight3D
var _on := {}
var _left := 0.0


## Switches the device in compartment [param c] of [param shop] on or off.
func toggle(shop: StoreView, c: Dictionary, ware: Dictionary) -> void:
	var again := _on == c
	stop()
	if again:
		return
	_on = c
	_left = RUN_S
	var at := Vector3(float(c["x"]), float(c["y"]) + float(c["hoehe"]) + FLOAT, float(c["z"]))
	_card = Label3D.new()
	_card.font = UiFonts.title()
	_card.font_size = 32
	_card.pixel_size = CARD_PIXEL
	_card.outline_size = 6
	_card.outline_modulate = NeonPalette.SIGN_PANEL
	_card.modulate = NeonPalette.WINDOW_WARM
	_card.shaded = false
	_card.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_card.text = "%s\n%s" % [str(ware.get("name", "")), words_of(str(ware.get("id", "")))]
	_card.position = at
	shop.add_child(_card)
	_lamp = OmniLight3D.new()
	_lamp.light_color = NeonPalette.LAMP_WARM
	_lamp.light_energy = 0.8
	_lamp.omni_range = 1.6
	_lamp.position = at + Vector3(0, -FLOAT, 0)
	shop.add_child(_lamp)


func stop() -> void:
	_on = {}
	for n: Node3D in [_card, _lamp]:
		if is_instance_valid(n):
			n.queue_free()
	_card = null
	_lamp = null


static func words_of(id: String) -> String:
	for part: String in WORDS:
		if id.contains(part):
			return WORDS[part]
	return "Gerät eingeschaltet"


func _process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			stop()
