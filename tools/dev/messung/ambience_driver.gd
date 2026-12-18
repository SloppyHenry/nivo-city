extends SceneTree
## Ambience driver: loads the world, moves the camera through the districts and prints the
## layer levels of the district ambience (dB) per stop, plus the voiced AI cars.
## Run: godot --headless --path . -s tools/dev/messung/ambience_driver.gd

const SCENE := "res://src/world/world.tscn"
## Frames until the world stands, then frames per stop (levels settle in between).
const WARMUP := 240
const STOP := 300
## Name and position (x, z) of the stops: towers, culture mile, old town, park,
## station, industry, harbour, south town.
const STOPS: Array = [
	["Tuerme", 0.0, -100.0],
	["Kultur", -100.0, -380.0],
	["Altstadt", -330.0, -60.0],
	["Grenze Altstadt/Park", -300.0, 176.0],
	["Stadtpark", -320.0, 320.0],
	["Bahnhof", -20.0, 320.0],
	["Industrie", 340.0, -120.0],
	["Hafen", -700.0, 0.0],
	["Suedstadt", 0.0, 800.0],
]
const NAMES := ["Grund", "Verkehr", "Stimmen", "Wohnen", "Industrie", "Grillen", "Voegel", "Wasser"]

var _frames := 0
var _index := -1


func _initialize() -> void:
	change_scene_to_file(SCENE)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < WARMUP or (_frames - WARMUP) % STOP != 0:
		return false
	if _index >= 0:
		_report(STOPS[_index])
	_index += 1
	if _index >= STOPS.size():
		return true
	var cam: Node = current_scene.find_child("Camera3D", true, false)
	var s: Array = STOPS[_index]
	cam.call(&"jump_to", Vector3(float(s[1]), 0.0, float(s[2])))
	cam.set("distance", 12.0)
	cam.set("_idle", -1000.0)
	return false


func _report(s: Array) -> void:
	var amb: Node = current_scene.get_node_or_null("Ambience")
	if amb == null:
		print("ambience_driver: kein Ambience-Knoten")
		return
	var gains: PackedFloat32Array = amb.get("gains")
	var parts: PackedStringArray = []
	for i: int in gains.size():
		if gains[i] > 0.02:
			parts.append("%s %.0f dB" % [NAMES[i], amb.call(&"to_db", gains[i])])
	var voices: Node = current_scene.find_child("TrafficVoices", true, false)
	var playing := 0
	if voices != null:
		for p: Node in voices.get_children():
			playing += 1 if (p as AudioStreamPlayer3D).playing else 0
	print("%-22s %s | Autostimmen: %d" % [s[0], ", ".join(parts), playing])
