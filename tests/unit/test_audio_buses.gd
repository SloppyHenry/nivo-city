extends "res://tests/test_case.gd"
## Buses made while sound runs ([AudioBuses]).

const NAME := &"TestBus"


func test_bus_is_made_once_and_sends_where_it_should() -> void:
	var at := AudioBuses.ensure(NAME, &"Master")
	assert_eq(AudioServer.get_bus_name(at), String(NAME))
	assert_eq(AudioBuses.ensure(NAME, &"Master"), at)
	AudioServer.add_bus_effect(at, AudioEffectReverb.new())
	assert_eq(AudioBuses.bare(NAME, &"Master"), at)
	assert_eq(AudioServer.get_bus_effect_count(at), 0)
	AudioBuses.send(at, &"SFX")
	assert_eq(AudioServer.get_bus_send(at), &"SFX")
	AudioServer.remove_bus(at)


## Only [AudioBuses] may change the table of buses, see there.
func test_nobody_else_makes_buses() -> void:
	var found := PackedStringArray()
	_search("res://src", found)
	assert_eq(found, PackedStringArray(["res://src/core/audio/audio_buses.gd"]))


static func _search(dir: String, found: PackedStringArray) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		_search(dir.path_join(d), found)
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string(dir.path_join(f))
		if text.contains("AudioServer.add_bus()") or text.contains("AudioServer.set_bus_name("):
			found.append(dir.path_join(f))
