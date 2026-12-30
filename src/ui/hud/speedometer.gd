class_name Speedometer
extends PanelContainer
## Speed and battery while driving, bottom right above the menu buttons: a big number in km/h
## inside a neon arc, below it the battery of the own car with percent and range. Fades in and
## out; amber below [constant LOW], below [constant EMPTY] the bar pulses gently (not with
## `display.reduce_flashing`). Display only.

const DIAL := Vector2(92.0, 70.0)
const RADIUS := 38.0
## The arc: from lower left over the top to lower right (radians).
const FROM := PI * 0.8
const SPAN := PI * 1.4
const WIDTH := 4.0
const FADE_S := 0.35
const LOW := 20
const EMPTY := 10
## One pulse of the empty battery (s).
const PULSE_S := 1.6
const WORDS := {
	"de": {"range": "%d %% · %s km", "charging": "lädt"},
	"en": {"range": "%d %% · %s km", "charging": "charging"},
}

## True while the player sits in a car ([HudView]).
var driving := false
## [speed, top speed] of the car in m/s.
var motion := Callable()
var _car: Dictionary = {}
var _dial := Control.new()
var _number: Label
var _unit: Label
var _battery: VBoxContainer
var _bar: ProgressBar
var _text: Label
var _share := 0.0
var _time := 0.0


func _init(look: HudLook) -> void:
	name = "Speedometer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudParts.set_glass(self, look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 4))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_dial.custom_minimum_size = DIAL
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.draw.connect(_draw_dial)
	_number = _centred(HudParts.label(look.text, HudParts.SIZE + 13, not look.framed, true))
	_number.offset_top = 14.0
	_unit = _centred(HudParts.label(look.dim, HudParts.SIZE_SMALL - 2, not look.framed))
	_unit.offset_top = 41.0
	_unit.text = "km/h"
	box.add_child(_dial)
	_battery = VBoxContainer.new()
	_battery.add_theme_constant_override("separation", 1)
	_bar = HudParts.bar(NeonPalette.NEON_GREEN, 4.0)
	_battery.add_child(_bar)
	_text = HudParts.label(look.text, HudParts.SIZE_SMALL - 1, not look.framed)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battery.add_child(_text)
	box.add_child(_battery)
	add_child(box)
	visible = false
	modulate.a = 0.0


## The battery of the own car: {akku, reichweite_m, laedt}, {} in another car.
func show_car(car: Dictionary) -> void:
	_car = car
	_battery.visible = not car.is_empty()
	if car.is_empty():
		return
	var percent := int(car.get("akku", 0))
	_bar.value = percent / 100.0
	_text.text = battery_text(car, TranslationServer.get_locale())
	var color := battery_color(percent)
	NeonMenuStyle.style_progress_bar(_bar, 4.0, color)
	_text.add_theme_color_override("font_color", color if percent < LOW else NeonPalette.UI_TEXT)


## "82 % · 12,3 km", with "lädt" at the charging post.
static func battery_text(car: Dictionary, locale: String) -> String:
	var english := locale.to_lower().begins_with("en")
	var words: Dictionary = WORDS["en" if english else "de"]
	var km := "%.1f" % (float(car.get("reichweite_m", 0)) / 1000.0)
	if not english:
		km = km.replace(".", ",")
	var out: String = words["range"] % [int(car.get("akku", 0)), km]
	if car.get("laedt", false):
		out += " · " + str(words["charging"])
	return out


static func battery_color(percent: int) -> Color:
	return NeonPalette.TUNNEL_SHOW if percent < LOW else NeonPalette.NEON_GREEN


static func kmh(speed: float) -> int:
	return roundi(absf(speed) * PlayerCarModel.KMH)


func _process(delta: float) -> void:
	var wanted := driving and Settings.data.display.show_speedometer
	modulate.a = move_toward(modulate.a, 1.0 if wanted else 0.0, delta / FADE_S)
	visible = modulate.a > 0.0
	if not visible:
		return
	_time = fmod(_time + delta, PULSE_S)
	_pulse()
	if not wanted or not motion.is_valid():
		return
	var at: Vector2 = motion.call()
	_number.text = str(kmh(at.x))
	var share := clampf(absf(at.x) / maxf(at.y, 1.0), 0.0, 1.0)
	if not is_equal_approx(share, _share):
		_share = share
		_dial.queue_redraw()


func _pulse() -> void:
	var empty := not _car.is_empty() and int(_car.get("akku", 0)) < EMPTY
	var still: bool = not empty or Settings.data.display.reduce_flashing
	_bar.modulate.a = 1.0 if still else 0.65 + 0.35 * cos(TAU * _time / PULSE_S)


func _draw_dial() -> void:
	var mid := Vector2(_dial.size.x * 0.5, RADIUS + WIDTH)
	var track := Color(NeonPalette.UI_TEXT_DIM, 0.35)
	_dial.draw_arc(mid, RADIUS, FROM, FROM + SPAN, 48, track, WIDTH, true)
	if _share <= 0.0:
		return
	var to := FROM + SPAN * _share
	var glow := Color(NeonPalette.NEON_CYAN, 0.22)
	_dial.draw_arc(mid, RADIUS, FROM, to, 48, glow, WIDTH * 2.4, true)
	_dial.draw_arc(mid, RADIUS, FROM, to, 48, NeonPalette.NEON_CYAN, WIDTH, true)


func _centred(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_dial.add_child(label)
	return label
