class_name CinemaBrowser
extends RefCounted
## Where the browser program of the cinema lies (native/cinema_browser). It is a package of its
## own: without it the game runs as usual and the screens show their still picture.

const SCREEN := &"CinemaScreen"
const FOLDER := "user://kino"
## Only in developer builds: another place of the program.
const DEV_VARIABLE := "NIVO_CINEMA_BROWSER"

const PROGRAMS: Dictionary[String, String] = {
	"macOS": "Nivo Cinema.app/Contents/MacOS/nivo-cinema",
	"Windows": "nivo-cinema.exe",
	"Linux": "nivo-cinema",
}


## Absolute path of the program; "" if it is not installed.
static func path() -> String:
	if not ClassDB.class_exists(SCREEN):
		return ""
	if OS.is_debug_build() and OS.has_environment(DEV_VARIABLE):
		return _existing(OS.get_environment(DEV_VARIABLE))
	var program: String = PROGRAMS.get(OS.get_name(), "")
	if program.is_empty():
		return ""
	return _existing(ProjectSettings.globalize_path(FOLDER).path_join(program))


static func _existing(file: String) -> String:
	return file if FileAccess.file_exists(file) else ""
