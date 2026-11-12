extends "res://tests/test_case.gd"
## Tests für AudioApplier: Stummschaltung und Wiederherstellung am Master-Bus.


## Die Standard-Einstellungen wieder anwenden; hält Tests von Server-Zuständen frei.
func after_each() -> void:
	AudioApplier.apply(AudioSettings.new())


## Ein Regler auf 0 macht den zugehörigen Bus stumm.
func test_zero_volume_mutes_bus() -> void:
	var settings := AudioSettings.new()
	settings.master = 0.0
	settings.music = 0.0
	AudioApplier.apply(settings)
	assert_true(
		AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "Master stumm bei 0."
	)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "Musik stumm bei 0.")


## Bei lautem Regler ist der Bus nicht stumm und die Lautstärke passt zum Wert.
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


## Wiederherstellung nach Fokusverlust entmutet nur, wenn der Regler > 0 ist.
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
