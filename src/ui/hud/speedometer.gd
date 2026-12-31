class_name Speedometer
extends PanelContainer
## Speed and battery while driving, bottom right above the menu buttons. Reads the values,
## fades in and out and pulses on an empty battery (not with `display.reduce_flashing`); the
## drawing is the chosen [SpeedoFace] (`display.speedometer_style`). Display only.

const FADE_S := 0.35
## One pulse of the empty battery (s).
const PULSE_S := 1.6
const WORDS := {"de": "lädt", "en": "charging"}

## True while the player sits in a car ([HudView]).
var driving := false
## [speed, top speed] of the car in m/s.
var motion := Callable()
var face: SpeedoFace
var _car: Dictionary = {}
var _style := ""
var _time := 0.0
var _kmh := 0
var _share := 0.0


func _init(look: HudLook) -> void:
	name = "Speedometer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudParts.set_glass(self, look, NeonMenuStyle.RADIUS_WINDOW, Vector2(6, 5))
	_wear(SpeedoStyles.DEFAULT)
	visible = false
	modulate.a = 0.0


## The battery of the own car: {akku, reichweite_m, laedt}, {} in another car.
func show_car(car: Dictionary) -> void:
	_car = car


## "12,3 km", or "lädt" at the charging post.
static func range_text(car: Dictionary, locale: String) -> String:
	var english := locale.to_lower().begins_with("en")
	if car.get("laedt", false):
		return WORDS["en" if english else "de"]
	var km := "%.1f km" % (float(car.get("reichweite_m", 0)) / 1000.0)
	return km if english else km.replace(".", ",")


static func kmh(speed: float) -> int:
	return roundi(absf(speed) * PlayerCarModel.KMH)


func _wear(style: String) -> void:
	if style == _style:
		return
	_style = style
	if face != null:
		face.free()
	face = SpeedoStyles.make(style)
	add_child(face)
	# The panel only grows by itself: a smaller style has to shrink it.
	reset_size()


func _process(delta: float) -> void:
	var wanted := driving and Settings.data.display.show_speedometer
	modulate.a = move_toward(modulate.a, 1.0 if wanted else 0.0, delta / FADE_S)
	visible = modulate.a > 0.0
	if not visible:
		return
	_wear(Settings.data.display.speedometer_style)
	_time = fmod(_time + delta, PULSE_S)
	if wanted and motion.is_valid():
		var at: Vector2 = motion.call()
		_kmh = kmh(at.x)
		_share = absf(at.x) / maxf(at.y, 1.0)
	var percent := int(_car.get("akku", -1)) if not _car.is_empty() else -1
	var blink := percent >= 0 and percent < SpeedoFace.EMPTY
	face.pulse = 1.0
	if blink and not Settings.data.display.reduce_flashing:
		face.pulse = 0.65 + 0.35 * cos(TAU * _time / PULSE_S)
	var before := face.custom_minimum_size
	var reach := range_text(_car, TranslationServer.get_locale()) if percent >= 0 else ""
	face.set_values(_kmh, _share, percent, reach)
	if face.custom_minimum_size != before:
		reset_size()
