extends "res://tools/dev/licht/gehweg_licht_lauf.gd"
## Sequence for [code]relief.gd[/code].

const SHOTS := "user://relief/"
const LOOKS: Dictionary[String, Vector2] = {
	"0_ohne": Vector2.ZERO,
	"1_relief": PavingRelief.RELIEF,
}
## More places (x, z), looked at from above in four directions: an alley, squares, old town.
const PLACES: Dictionary[String, Vector2] = {
	"gasse": Vector2(-307.9, 6.7),
	"markt": Vector2(-318.0, -52.0),
	"nachtmarkt": Vector2(243.0, -116.0),
}
const PLACES_OF_MAP: Dictionary[String, Vector2] = {
	"altstadt": Vector2(-850.0, 473.0),
	"kreuzung": Vector2(405.0, 169.0),
}
## Steps of the slow walk that shows flicker, and their length (m).
const WALK := 12
const STEP := 0.015


func start(args: PackedStringArray = []) -> void:
	if MapSource.active_dir == "" and "--orte" not in args:
		await super(args)
	elif not await _ready_for_places():
		print("GEHWEG: Welt nicht bereit")
		return
	WeatherView.forced = "klar"
	var places := PLACES if MapSource.active_dir == "" else PLACES_OF_MAP
	for place: String in places:
		await _around(place, places[place])
	print("GEHWEG ORTE FERTIG")


func _ready_for_places() -> bool:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var up := false
	for turn: int in 8:
		up = up or await _boot()
	if up:
		_cam = Camera3D.new()
		_cam.fov = 75.0
		_cam.near = 0.05
		_modes.avatar.get_parent().add_child(_cam)
	return up


func _around(place: String, at: Vector2) -> void:
	_modes.put(at, 0.0, 1)
	await _wait(20.0)
	var stand := _modes.avatar.global_position
	print("GEHWEG ORT %s: Figur bei %s" % [place, stand])
	var from := stand + Vector3.UP * 3.4
	for turn: int in 4:
		var ahead := Vector3.FORWARD.rotated(Vector3.UP, TAU * (turn + 0.5) / 4.0)
		var view := [from - ahead * 1.5, stand + ahead * 4.0]
		_look(view)
		await _wait(2.0)
		get_tree().paused = true
		await _compare(view, "%s_%d_klar" % [place, turn])
		if turn == 0:
			await _flicker(view, place)
		get_tree().paused = false


func _views(xf: Transform3D, door: Vector3, lamp: Vector3) -> Dictionary:
	var out := super(xf, door, lamp)
	out.erase("front")
	out["nah"] = [xf * (door + Vector3(3.5, 0.32, -3.2)), xf * (door + Vector3(-1.0, 0.05, -1.8))]
	return out


func _compare(view: Array, label: String) -> void:
	StreetLight.use(true, get_tree())
	var sum: Dictionary[String, float] = {}
	for turn: int in TURNS:
		for look: String in LOOKS:
			PavingRelief.use(LOOKS[look])
			sum[look] = sum.get(look, 0.0) + await _picture(view, "%s_%s" % [label, look]) / TURNS
	print("GEHWEG MITTEL %s: %s" % [label, sum])


## How much the lower half of the picture jumps to and fro on a slow walk: the share of the
## brightness that changes in one step and changes back in the next.
func _flicker(view: Array, label: String) -> void:
	for look: String in LOOKS:
		PavingRelief.use(LOOKS[look])
		var ahead: Vector3 = ((view[1] - view[0]) as Vector3).normalized()
		var last: Array[Image] = []
		var jump := 0.0
		for i: int in WALK:
			var go := ahead * STEP * i
			_look([view[0] + go, view[1] + go])
			for f: int in 3:
				await RenderingServer.frame_post_draw
			var image := get_tree().root.get_texture().get_image()
			image.convert(Image.FORMAT_L8)
			last.append(image)
			if last.size() > 2:
				jump += _jump(last) / (WALK - 2)
				last.pop_front()
		print("GEHWEG FLIMMERN %s %s: %.3f" % [label, look, jump])


func _jump(row: Array[Image]) -> float:
	var a := row[0].get_data()
	var b := row[1].get_data()
	var c := row[2].get_data()
	var sum := 0.0
	var from := a.size() / 2
	for i: int in range(from, a.size(), 3):
		var there := b[i] - a[i]
		var back := b[i] - c[i]
		if there * back > 0:
			sum += mini(absi(there), absi(back))
	return sum / ((a.size() - from) / 3.0)


func _save(label: String) -> void:
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")
