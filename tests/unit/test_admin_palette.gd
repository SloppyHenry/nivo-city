extends "res://tests/test_case.gd"
## Die Farben der Server-Verwaltung (`server/verwaltung/web/css/farben.css`) stammen aus
## [NeonPalette]; neu erzeugen mit `tools/server/palette_css.py`.

const CSS := "res://server/verwaltung/web/css/farben.css"


func test_css_farben_passen_zur_palette() -> void:
	var text := FileAccess.get_file_as_string(CSS)
	assert_false(text.is_empty(), "farben.css fehlt")
	var consts := (load("res://src/core/neon_palette.gd") as GDScript).get_script_constant_map()
	var found := 0
	for line: String in text.split("\n"):
		var m := RegEx.create_from_string("--([a-z-]+): #([0-9a-f]{6});").search(line)
		if m == null:
			continue
		var name := m.get_string(1).replace("-", "_").to_upper()
		var color: Variant = consts.get(name)
		assert_true(color is Color, "%s fehlt in NeonPalette" % name)
		if color is Color:
			assert_eq(m.get_string(2), (color as Color).to_html(false), name)
		found += 1
	assert_true(found >= 10, "zu wenige Farben: %d" % found)
