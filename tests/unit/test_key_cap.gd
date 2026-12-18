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
