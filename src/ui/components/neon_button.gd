class_name NeonButton
extends Button
## Neon-Knopf mit Auswahlpräfix und Glow-Puls; Maus-Hover holt den Fokus.
##
## Der Text wird immer aus [member _base_text] gebaut, damit kein Präfix doppelt entsteht.

const PREFIX: String = "> "
const GLOW_FACTOR: float = 1.6
const PULSE_TIME: float = 0.12

var _base_text: String = ""
var _tween: Tween


## Grundtext übernehmen und die Signale für Fokus und Maus-Hover verbinden.
func _ready() -> void:
	_base_text = text
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	mouse_entered.connect(_on_mouse_entered)


## Beschriftung setzen; ohne Fokus ohne Präfix, mit Fokus mit Präfix.
func set_label(value: String) -> void:
	_base_text = value
	text = PREFIX + value if has_focus() else value


## Hover ohne Fokus holt den Fokus, deaktivierte Knöpfe bleiben ohne Fokus.
func _on_mouse_entered() -> void:
	if not disabled and not has_focus():
		grab_focus()


## Fokus: Präfix voranstellen und kurz aufleuchten.
func _on_focus_entered() -> void:
	text = PREFIX + _base_text
	_pulse()


## Fokus raus: Text ohne Präfix und den Glow zurücknehmen.
func _on_focus_exited() -> void:
	text = _base_text
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate = Color.WHITE


## Alten Puls verwerfen und von einem hellen Modulate-Wert auf Weiß blenden.
func _pulse() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	modulate = NeonPalette.hdr(Color.WHITE, GLOW_FACTOR)
	_tween.tween_property(self, "modulate", Color.WHITE, PULSE_TIME * 2.0)
