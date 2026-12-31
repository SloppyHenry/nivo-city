extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sequence for [code]licht_orte.gd[/code]. Arguments: `tag=vorher` (start of the file names),
## `nur=tuerme,markt` (only these places), `wetter=klar,regen,schnee`, `innen=0` (no rooms),
## `auto=0` (no pictures with the own car), `licht=0.35,1` (own headlight at these energies),
## `abstand=8` (own car to the wall, m), `orte=res://…json` (another list of places).

const OUT := "res://.tmp/shots/licht/"
const PLACES_FILE := "res://tools/dev/bilder/licht_orte.json"
## Clubs and pubs for the inside pictures (model file names).
const ROOMS: PackedStringArray = ["grossraumdisco", "brauhaus"]
const FOV := 75.0
## Places for the own car with its headlights on the nearest wall.
const CAR_PLACES: PackedStringArray = ["feuerwache", "ueberstrahlt", "kulturmeile", "suedstadt"]
const CAR_WAIT := 2.0
## Seconds until the weather has settled and until a new place is loaded.
const WEATHER_WAIT := 9.0
const PLACE_WAIT := 3.0

var _args := {
	"tag": "jetzt",
	"nur": "",
	"wetter": "klar,regen,schnee",
	"innen": "1",
	"auto": "1",
	"licht": "",
	"abstand": "8",
	"orte": PLACES_FILE,
}
var _scene: Node3D


func start() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.contains("="):
			_args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	AudioServer.set_bus_mute(0, true)
	if not await _boot():
		print("LICHT FEHLER: Welt nicht bereit")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_cam.fov = FOV
	_scene = get_tree().current_scene.find_child("Scene3D", true, false) as Node3D
	_scene.add_child(_cam)
	_hud(false)
	var neon := _scene.find_child("CityNeon", true, false)
	print("LICHT Neon: ", "none" if neon == null else [neon.get("tubes"), neon.get("signs")])
	await _tour(str(_args["tag"]))
	print("LICHT ENDE")


## All places in every weather, then the rooms.
func _tour(tag: String) -> void:
	for weather: String in str(_args["wetter"]).split(",", false):
		_weather(weather)
		await _wait(WEATHER_WAIT)
		for place: Dictionary in _places():
			await _stand(place)
			await _picture("%s_%s_%s" % [tag, place["name"], weather])
			if _args["auto"] == "1" and place["name"] in CAR_PLACES and weather != "regen":
				await _own_car("%s_auto_%s_%s" % [tag, place["name"], weather])
	if _args["innen"] == "1":
		_weather("klar")
		await _rooms(tag)


func _places() -> Array:
	var only := str(_args["nur"]).split(",", false)
	var all: Array = JSON.parse_string(FileAccess.get_file_as_string(str(_args["orte"])))
	return all.filter(func(p: Dictionary) -> bool: return only.is_empty() or p["name"] in only)


## Camera at the place; the player's figure stands behind it, so the city loads around it.
func _stand(place: Dictionary) -> void:
	var eye: Array = place["eye"]
	var to: Array = place["to"]
	var from := Vector3(eye[0], eye[1], eye[2])
	var goal := Vector3(to[0], to[1], to[2])
	var back := (from - goal).normalized() * 3.0
	_modes.put(Vector2(from.x + back.x, from.z + back.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	_modes.avatar.visible = false
	_look(from, goal)
	await _wait(PLACE_WAIT)


## The own car in front of the nearest wall: as the player sees it, and from the side.
func _own_car(label: String) -> void:
	var drive := get_tree().current_scene.get_node("DriveController") as DriveController
	var life := _scene.find_child("CityLife", true, false) as CityLife
	var eye := Vector2(_cam.global_position.x, _cam.global_position.z)
	var way := _to_wall(life.walls, eye)
	var ahead := way.normalized()
	var gap := float(_args["abstand"])
	var spot := eye + ahead * maxf(way.length() - gap, 0.0)
	var car := drive.build_car(
		NeonPalette.NEON_COLORS[1], VehicleModels.PLAYER_TYPE, spot, atan2(ahead.x, ahead.y)
	)
	car.camera.make_current()
	await _wait(CAR_WAIT)
	await _picture(label)
	var side := Vector2(-ahead.y, ahead.x)
	var from := spot + side * 3.5 - ahead * 5.0
	var goal := spot + ahead * gap * 0.7
	var y := car.position.y
	_look(Vector3(from.x, y + 2.8, from.y), Vector3(goal.x, y + 0.8, goal.y))
	await _wait(CAR_WAIT)
	await _picture(label + "_seite")
	for energy: String in str(_args["licht"]).split(",", false):
		(car.get_node("Scheinwerfer") as SpotLight3D).light_energy = float(energy)
		await _picture("%s_seite_%s" % [label, energy])
	car.queue_free()


## Way from [param eye] to the nearest building, straight ahead (-z) without one.
static func _to_wall(walls: FootprintGrid, eye: Vector2) -> Vector2:
	var best := Vector2(0.0, -30.0)
	for k: int in 32:
		var dir := Vector2.from_angle(TAU * k / 32.0)
		for step: int in range(2, 60):
			var at := dir * step * 0.5
			if walls.blocks(Vector3(eye.x + at.x, 1.5, eye.y + at.y)):
				if at.length() < best.length():
					best = at
				break
	return best


func _weather(name: String) -> void:
	_host.server_core().clock.seconds = LATE
	WeatherView.forced = name


## Two pictures of every room in [constant ROOMS].
func _rooms(tag: String) -> void:
	for v: NightVenues.Venue in _use.venues.list:
		if not v.model.get_file() in ROOMS:
			continue
		_host.server_core().clock.seconds = LATE
		await _enter(v)
		var box := AABB()
		var any := false
		for s: Dictionary in v.stands:
			if s["innen"]:
				box = box.expand(s["pos"]) if any else AABB(s["pos"], Vector3.ZERO)
				any = true
		var mid := box.get_center()
		var eye := box.position + Vector3.UP * 2.2
		_look(v.xf * eye, v.xf * Vector3(mid.x, box.position.y + 0.8, mid.z))
		await _wait(PLACE_WAIT)
		await _picture("%s_innen_%s" % [tag, v.model.get_file()])


## Saves the picture and prints brightness, share of burnt-out pixels, color and frame time.
func _picture(label: String) -> void:
	var ms := await _frame_ms()
	await get_tree().process_frame
	var img := get_tree().root.get_texture().get_image()
	img.save_png(OUT + label + ".png")
	img.convert(Image.FORMAT_RGB8)
	img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	var lum: Array[float] = []
	var burnt := 0
	var vivid := 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c := img.get_pixel(x, y)
			lum.append(c.get_luminance())
			burnt += int(minf(c.r, minf(c.g, c.b)) > 0.93)
			vivid += int(c.s > 0.55 and c.v > 0.55)
	lum.sort()
	var n := lum.size()
	print(
		(
			"LICHT %-34s median=%.3f p90=%.3f weiss=%.2f%% bunt=%.2f%% draw=%d ms=%.1f"
			% [
				label,
				lum[n / 2],
				lum[n * 9 / 10],
				100.0 * burnt / n,
				100.0 * vivid / n,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				ms
			]
		)
	)
