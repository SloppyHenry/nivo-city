extends "res://tests/test_case.gd"
## Credits of foreign material ([LicenseRegister], native/rust/src/lizenzen): every sound, font,
## logo, icon and menu picture has an entry with an allowed license, and the page can show
## everything it lists.
##
## If a file is named here: add it to assets/audio/CREDITS.toml (sounds) or assets/CREDITS.md
## (fonts, pictures, our own generated sounds).

const ASSETS := "res://assets/"
const FOLDERS: Array[String] = ["audio", "fonts", "icons", "logo", "ui"]
const TYPES: Array[String] = [
	"wav",
	"ogg",
	"mp3",
	"flac",
	"ttf",
	"otf",
	"woff",
	"woff2",
	"txt",
	"png",
	"webp",
	"jpg",
	"jpeg",
	"svg",
	"ico",
	"icns"
]
const SECTIONS := ["projekt", "musik", "klaenge", "modelle", "schriften", "software"]
## Files the page reads that Godot does not export by itself.
const PACKED := [
	"LICENSE",
	"assets/CREDITS.md",
	"assets/audio/CREDITS.toml",
	"assets/fonts/*.txt",
	"assets/licenses/*.txt",
]


func test_every_file_has_valid_credits() -> void:
	var files := _all_files()
	for folder: String in FOLDERS:
		assert_true(not _files(folder).is_empty(), "Dateien gefunden: %s" % folder)
	assert_true(files.size() > 90, "Dateien gefunden: %d" % files.size())
	for problem: String in LicenseRegister.problems(files):
		assert_true(false, problem)


## A file nobody entered is reported by its path.
func test_a_missing_entry_is_reported() -> void:
	for path: String in [
		"audio/sfx/not_registered.wav",
		"ui/radio/not_registered.png",
		"ui/new_folder/not_registered.svg",
		"icons/not_registered.png",
		"logo/not_registered.svg",
	]:
		var files := _all_files()
		files.append(path)
		var found := LicenseRegister.problems(files)
		assert_eq(found.size(), 1, "Genau ein Fund: %s" % found)
		assert_true(path in "".join(found), "Der Pfad steht im Fund: %s" % path)


func test_the_page_lists_every_section() -> void:
	var ids: Array = []
	for section: Dictionary in LicenseRegister.sections():
		ids.append(section["id"])
		assert_true(not (section["gruppen"] as Array).is_empty(), "Leer: %s" % section["id"])
	assert_eq(ids, SECTIONS, "Abschnitte.")


## Every radio track is on the page, those under CC BY with author, source and license link.
func test_all_radio_tracks_are_listed() -> void:
	var raw := FileAccess.get_file_as_string(LicenseRegister.MUSIC)
	var tracks: Array = (JSON.parse_string(raw) as Dictionary)["titel"]
	var listed := 0
	for group: Dictionary in _section("musik")["gruppen"]:
		if group["titel"] == "Menümusik":
			continue
		for entry: Dictionary in group["eintraege"]:
			listed += 1
			for key: String in ["werk", "urheber", "lizenz", "lizenz_url", "quelle", "aenderungen"]:
				assert_true(not str(entry[key]).is_empty(), "%s fehlt: %s" % [key, entry["werk"]])
	assert_eq(listed, tracks.size(), "Titel im Katalog.")


func test_every_license_text_can_be_read() -> void:
	for section: Dictionary in LicenseRegister.sections():
		for group: Dictionary in section["gruppen"]:
			for entry: Dictionary in group["eintraege"]:
				for reference: String in entry["texte"]:
					var text := LicenseRegister.text([reference])
					assert_true(text.length() > 100, "%s: %s" % [entry["werk"], reference])
	for entry: Dictionary in _section("schriften")["gruppen"][0]["eintraege"]:
		assert_true("SIL OPEN FONT LICENSE" in LicenseRegister.text(entry["texte"]), "OFL-Text.")


## Software without a link needs its full text in the game.
func test_all_software_has_a_license_text() -> void:
	for group: Dictionary in _section("software")["gruppen"]:
		for entry: Dictionary in group["eintraege"]:
			assert_true(
				not (entry["texte"] as Array).is_empty(),
				"Lizenztext fehlt: %s (%s)" % [entry["werk"], entry["lizenz"]]
			)


## The client packages carry the files; the servers show no page.
func test_the_client_exports_contain_the_sources() -> void:
	var presets := ConfigFile.new()
	assert_eq(presets.load("res://export_presets.cfg"), OK, "export_presets.cfg.")
	for section: String in presets.get_sections():
		if not presets.has_section_key(section, "include_filter"):
			continue
		if bool(presets.get_value(section, "dedicated_server")):
			continue
		var filter := str(presets.get_value(section, "include_filter")).split(",")
		for pattern: String in PACKED:
			assert_true(
				filter.has(pattern), "%s: %s" % [presets.get_value(section, "name"), pattern]
			)


func _section(id: String) -> Dictionary:
	for section: Dictionary in LicenseRegister.sections():
		if section["id"] == id:
			return section
	return {}


func _all_files() -> PackedStringArray:
	var out := PackedStringArray()
	for folder: String in FOLDERS:
		out.append_array(_files(folder))
	return out


## Media and license files below assets/[param folder], as paths below assets/.
func _files(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file: String in DirAccess.get_files_at(ASSETS + folder):
		if TYPES.has(file.get_extension().to_lower()):
			out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(ASSETS + folder):
		if not sub.begins_with("_"):
			out.append_array(_files(folder.path_join(sub)))
	return out
