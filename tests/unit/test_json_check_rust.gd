extends "res://tests/test_case.gd"
## Die Rust-Prüfung auf reines JSON (JsonCheckNative) urteilt wie JsonKinds._is_json.


func test_rust_matches_gdscript() -> void:
	if not ClassDB.class_exists(JsonKinds.NATIVE):
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var deep: Variant = []
	for _i: int in GameMessage.MAX_DEPTH + 2:
		deep = [deep]
	var cases: Array = [
		[],
		{},
		[1, 2.5, "a", null, true, {"k": [1, {"x": "y"}]}],
		{"a": {"b": {"c": 1}}},
		[INF],
		[NAN],
		[Vector2(1, 2)],
		{1: "zahl als Schlüssel"},
		{&"name": "StringName als Schlüssel"},
		[&"sn"],
		[Node],
		deep,
		[] as Array[String],
		["a", "b"] as Array[String],
		[Vector2.ZERO] as Array[Vector2],
		{"a": 1} as Dictionary[String, int],
		{1: 1} as Dictionary[int, int],
	]
	for v: Variant in cases:
		var gd := JsonKinds._is_json(v, 0)
		var rs: bool = ClassDB.class_call_static(
			JsonKinds.NATIVE, &"is_json", v, GameMessage.MAX_DEPTH
		)
		assert_eq(rs, gd, "gleiches Urteil für %s" % str(v).left(60))
