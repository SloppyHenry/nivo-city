extends "res://tests/test_case.gd"
## Every stored option must be read by the game: a slider that nothing reads does nothing.
## Searches the sources for reads through `Settings.data.<section>`, a variable holding that
## section or a parameter of its type. The settings menu and the data classes don't count.

const TYPES := {
	"display": "DisplaySettings",
	"graphics": "GraphicsSettings",
	"audio": "AudioSettings",
	"controls": "ControlsSettings",
	"network": "NetworkSettings",
}
## Files that only store or show the values.
const SKIP: PackedStringArray = [
	"res://src/ui/settings_menu/",
	"res://src/core/settings/settings_data.gd",
	"res://src/core/settings/display_settings.gd",
	"res://src/core/settings/graphics_settings.gd",
	"res://src/core/settings/graphics_presets.gd",
	"res://src/core/settings/audio_settings.gd",
	"res://src/core/settings/controls_settings.gd",
	"res://src/core/settings/network_settings.gd",
]
## Options without a reader of their own, with the reason.
const NO_READER := {
	"graphics/preset": "only names the row of GraphicsPresets that set the other options",
}
const DOC := "res://docs/tech/SETTINGS.md"


func test_every_option_is_read_somewhere() -> void:
	var sources := _sources()
	var cfg := SettingsData.new().to_config()
	for section: String in cfg.get_sections():
		assert_true(TYPES.has(section), "Sektion %s fehlt in diesem Test" % section)
		for key: String in cfg.get_section_keys(section):
			if NO_READER.has(section + "/" + key):
				continue
			assert_true(
				_is_read(sources, section, key),
				"Einstellung %s/%s wird nirgends gelesen und bewirkt nichts" % [section, key]
			)


## The search itself: assignments and foreign fields of the same name are no reads.
func test_search_tells_reads_from_writes() -> void:
	var read := ["var g := Settings.data.graphics\nenv.x = g.glow"]
	var typed := ["func f(settings: GraphicsSettings) -> void:\n\tx(settings.glow)"]
	var written := ["Settings.data.graphics.glow = 1.0"]
	var foreign := ["var g := Settings.data.display\nx = g.glow"]
	assert_true(_is_read(read, "graphics", "glow"))
	assert_true(_is_read(typed, "graphics", "glow"))
	assert_true(_is_read(["if Settings.data.graphics.glow == 1.0:"], "graphics", "glow"))
	assert_false(_is_read(written, "graphics", "glow"))
	assert_false(_is_read(foreign, "graphics", "glow"))
	assert_false(_is_read(["# Settings.data.graphics.glow"], "graphics", "glow"))


func test_every_option_is_documented() -> void:
	var text := FileAccess.get_file_as_string(DOC)
	if text.is_empty():
		return  # exported builds carry no docs
	var cfg := SettingsData.new().to_config()
	for section: String in cfg.get_sections():
		for key: String in cfg.get_section_keys(section):
			assert_true(text.contains("| `%s` |" % key), "%s/%s fehlt in %s" % [section, key, DOC])


## Texts of all scripts that may read options, without comments.
func _sources() -> Array:
	var out: Array = []
	var folders: Array[String] = ["res://src"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder + "/" + sub)
		for file: String in DirAccess.get_files_at(folder):
			var path := folder + "/" + file
			if not file.ends_with(".gd") or _skipped(path):
				continue
			var text := FileAccess.get_file_as_string(path)
			if text.contains("Settings"):
				out.append(text)
	return out


func _skipped(path: String) -> bool:
	for part: String in SKIP:
		if path.begins_with(part):
			return true
	return false


func _is_read(sources: Array, section: String, key: String) -> bool:
	for source: String in sources:
		var code := RegEx.create_from_string("(?m)#.*$").sub(source, "", true)
		var holders := _holders(code, section)
		var any := "(?:\\bdata\\.%s%s)" % [section, holders]
		if RegEx.create_from_string(any + "\\.%s\\b(?!\\s*=[^=])" % key).search(code) != null:
			return true
		# By name: `settings.get(field)` with the key in a table of the same file.
		var by_name := RegEx.create_from_string(any + "\\.get\\(").search(code) != null
		if by_name and code.contains('"%s"' % key):
			return true
	return false


## Regex part "|\bname|…" for the variables and parameters holding [param section].
func _holders(code: String, section: String) -> String:
	var out := ""
	var typed := "\\b(\\w+)\\s*:\\s*%s\\b" % TYPES[section]
	var assigned := "\\bvar (\\w+)\\s*:?=\\s*Settings\\.data\\.%s\\b(?!\\.)" % section
	for pattern: String in [typed, assigned]:
		for hit: RegExMatch in RegEx.create_from_string(pattern).search_all(code):
			out += "|\\b" + hit.get_string(1)
	return out
