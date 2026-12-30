class_name AudioApplier
extends RefCounted
## Applies AudioSettings to the AudioServer (bus name → field name).
##
## Pure helper class (static): linear 0.0 to 1.0 is converted to decibels.

const BUS_NAMES: Dictionary = {
	&"Master": "master",
	&"Music": "music",
	&"SFX": "sfx",
	&"Ambience": "ambience",
}
## Music from other cars: the bus only exists in a running game ([CarStereoVoice]).
const CARS_BUS := &"AutoMusik"


## Sets the volumes of the four buses; missing buses are reported.
static func apply(settings: AudioSettings) -> void:
	for bus_name: StringName in BUS_NAMES:
		var index: int = AudioServer.get_bus_index(bus_name)
		if index < 0:
			push_warning("Audio-Bus %s fehlt" % bus_name)
			continue
		var field: String = String(BUS_NAMES[bus_name])
		var volume: float = float(settings.get(field))
		_set_bus(index, volume)
	var cars: int = AudioServer.get_bus_index(CARS_BUS)
	if cars >= 0:
		_set_bus(cars, settings.other_cars)


static func _set_bus(index: int, volume: float) -> void:
	AudioServer.set_bus_mute(index, volume <= 0.0)
	if volume > 0.0:
		AudioServer.set_bus_volume_db(index, linear_to_db(volume))


## Master mute for focus loss. Unmuting only happens if the
## master volume is greater than 0: a slider at 0 stays muted.
static func set_focus_muted(muted: bool, master_volume: float = 1.0) -> void:
	var index: int = AudioServer.get_bus_index(&"Master")
	if index >= 0:
		AudioServer.set_bus_mute(index, muted or master_volume <= 0.0)
