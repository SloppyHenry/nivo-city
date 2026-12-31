extends SceneTree
## Window check of all house models, inside against outside (Rust `interior/fassade/`). Fails
## if a house has more defects than the list of known ones ([constant KNOWN]) says, or if the
## table of facade windows ([constant TABLE]) does not match the models. Only new and changed
## models are measured, the list holds a checksum of each file. The table is built into the Rust
## library (`interior/ausblick.rs`): rebuild it after writing.
##   godot --headless --path . -s res://tools/dev/innenraum/fenster_pruefen.gd
## After changes to house models, look at the reported lines and take over the new state:
##   godot --headless --path . -s res://tools/dev/innenraum/fenster_pruefen.gd -- schreiben

const NATIVE := &"FacadeNative"
const MODELS := "res://assets/models"
const KNOWN := "res://tests/data/window_defects.json"
const TABLE := "res://resources/interiors/fenster.json"
const UNITS := "res://resources/interiors/einheiten.json"
const HOUSES := "res://resources/interiors/gebaeude.json"
## Entries by hand, for houses only the build menu knows.
const BY_HAND := "res://resources/interiors/innenraeume.json"
## Folders without houses.
const NO_HOUSES: Array[String] = [
	"arena",
	"baeume",
	"blumen",
	"buesche",
	"gras",
	"menschen",
	"nivopixelv2",
	"fahrzeuge",
	"busse",
	"strasse",
	"strassenkehren",
	"waren",
	"innen",
	"park",
	"partyschiff",
	"kleinkram",
	"garten",
	"ubahn",
	"baustelle",
	"fahrgeschaefte",
]


func _initialize() -> void:
	if not ClassDB.class_exists(NATIVE):
		print("Windows: skipped (no Rust library)")
		quit()
		return
	var start := Time.get_ticks_msec()
	var models := _models()
	var res: Dictionary = ClassDB.class_call_static(
		NATIVE,
		&"check",
		ProjectSettings.globalize_path(MODELS),
		models,
		_homes(),
		_text(KNOWN),
		_text(TABLE)
	)
	var errors: PackedStringArray = res["errors"]
	var hints: PackedStringArray = res["hints"]
	var write := OS.get_cmdline_user_args().has("schreiben")
	var measured: int = res["measured"]
	if measured > 0:
		var slow: PackedStringArray = res["slow"]
		print("Windows: %d houses new or changed, slowest: %s" % [measured, ", ".join(slow)])
	for line: String in errors:
		print("  NEW %s" % line)
	if write:
		FileAccess.open(KNOWN, FileAccess.WRITE).store_string(res["known"])
		FileAccess.open(TABLE, FileAccess.WRITE).store_string(res["table"])
		print("Windows: lists written")
		errors.clear()
	elif measured > 0 or not hints.is_empty():
		var text := "Windows: the list is out of date (%d known defects are gone), run with -- schreiben"
		print(text % hints.size())
	var seconds := (Time.get_ticks_msec() - start) / 1000.0
	print("Windows: %d houses, %d new defects, %.1f s" % [models.size(), errors.size(), seconds])
	quit(mini(errors.size(), 1))


## The houses with homes and their entries in the catalog, as JSON.
static func _homes() -> String:
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(UNITS))
	var houses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOUSES))
	houses.merge(JSON.parse_string(FileAccess.get_file_as_string(BY_HAND)), true)
	var out := {}
	for model: String in units:
		out[model] = houses[model]
	return JSON.stringify(out, "", true)


static func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


static func _models() -> PackedStringArray:
	var out := PackedStringArray()
	for group: String in DirAccess.get_directories_at(MODELS):
		if NO_HOUSES.has(group):
			continue
		for file: String in DirAccess.get_files_at(MODELS.path_join(group)):
			if file.ends_with(".glb"):
				out.append(group + "/" + file.get_basename())
	out.sort()
	return out
