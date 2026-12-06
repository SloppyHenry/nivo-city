extends "res://tests/test_case.gd"
## Tests for AudioApplier: muting and restoring on the master bus.


## Apply the default settings again; keeps tests free of server states.
func after_each() -> void:
	AudioApplier.apply(AudioSettings.new())


## A slider at 0 mutes the matching bus.
func test_zero_volume_mutes_bus() -> void:
	var settings := AudioSettings.new()
	settings.master = 0.0
	settings.music = 0.0
	AudioApplier.apply(settings)
	assert_true(
		AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Master stumm bei 0."
	)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "Musik stumm bei 0.")


## With a loud slider the bus isn't muted and the volume matches the value.
func test_positive_volume_sets_level() -> void:
	var settings := AudioSettings.new()
	settings.master = 0.5
	settings.music = 0.7
	AudioApplier.apply(settings)
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Master hörbar.")
	assert_almost_eq(
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music")),
		linear_to_db(0.7),
		0.001,
		"Musik-Pegel folgt dem Regler."
	)


## Restoring after focus loss only unmutes if the slider is > 0.
func test_focus_restore_keeps_zero_muted() -> void:
	AudioApplier.set_focus_muted(true, 0.5)
	assert_true(
		AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Fokusverlust stumm."
	)
	AudioApplier.set_focus_muted(false, 0.0)
	assert_true(
		AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Regler 0 bleibt stumm."
	)
	AudioApplier.set_focus_muted(false, 0.8)
	assert_false(
		AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Regler > 0 wird hörbar."
	)
