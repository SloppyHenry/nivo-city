extends "res://tests/test_case.gd"
## Key cap hints: pairs to text and back.


func test_join_and_split_round_trip() -> void:
	var pairs := [["WASD", "laufen"], ["G", "Ich/3. Person"]]
	var text := KeyCap.join(pairs)
	assert_eq(text, "WASD: laufen · G: Ich/3. Person")
	assert_eq(KeyCap.split(text), pairs)


func test_keyless_parts_stay_messages() -> void:
	var parts := KeyCap.split("Dein Taxi ist da · E: einsteigen")
	assert_eq(parts, [["", "Dein Taxi ist da"], ["E", "einsteigen"]])


func test_long_text_before_colon_is_a_message() -> void:
	var parts := KeyCap.split("Straßen neu geladen (3 Kanten): fertig")
	assert_eq(str(parts[0][0]), "")


func test_single_letters_sit_on_square_keys() -> void:
	for key: String in ["W", "E", "J", "I"]:
		var cap := KeyCap.cap(key, 7)
		var low := cap.custom_minimum_size
		assert_eq(low.x, low.y, "Taste %s ist quadratisch" % key)
		var box := cap.get_theme_stylebox("panel")
		assert_true(box.get_minimum_size().x + 7.0 * 0.6 < low.x, "Buchstabe passt hinein")
		cap.free()


func test_capitals_are_centred_on_the_face() -> void:
	for height: float in [12.0, 13.0, 18.0]:
		var base := KeyCapLabel.baseline(height, 7)
		var above := base - KeyCapLabel.CAP_HEIGHT * 7.0 - KeyCapLabel.RIM_TOP
		var below := height - KeyCapLabel.RIM_BOTTOM - base
		assert_true(absf(above - below) < 0.01, "gleich viel Luft oben und unten")


func test_toasts_say_and_dismiss() -> void:
	var toast := HudToast.new("Probe")
	toast.say("Gespeichert", 2.0)
	assert_true(toast.visible)
	toast.say_keys("Mia klingelt · T: Türöffner", 2.0)
	assert_eq(toast.get_child_count(), 2, "Glas und eine Zeile")
	toast.dismiss()
	assert_false(toast.visible)
	toast.free()
