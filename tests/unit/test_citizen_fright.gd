extends "res://tests/test_case.gd"
## Frightened faces and dodge movements of people ([CitizenFright], [CitizenReact]).

const CODES: Array[int] = [
	CitizenReact.SCARED,
	CitizenReact.HOP,
	CitizenReact.BACK,
	CitizenReact.ROLL,
	CitizenReact.RUN,
	CitizenReact.STAGGER
]


func _body() -> CitizenBody:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var body := CitizenBody.new()
	body.setup(CitizenProfileGenerator.generate(rng))
	return body


func test_faces_fit_their_cells_and_differ() -> void:
	var seen := {}
	for rows: Array in MonitorFrightCells.FACES:
		assert_true(rows.size() + MonitorFrightCells.AT.y <= MonitorFrightCells.CELL.y)
		for row: String in rows:
			assert_true(row.length() + MonitorFrightCells.AT.x <= MonitorFrightCells.CELL.x)
		seen["".join(PackedStringArray(rows))] = true
	assert_eq(seen.size(), 4, "different faces")


func test_the_atlas_has_the_frightened_row() -> void:
	var img := MonitorFrightCells.extend(MonitorFace.ATLAS).get_image()
	assert_eq(img.get_size(), MonitorFace.GRID * MonitorFrightCells.CELL)
	for i: int in MonitorFrightCells.NAMES.size():
		var cell := MonitorFace.CELLS.find(MonitorFrightCells.NAMES[i])
		assert_eq(cell, 24 + i, "own cell")
		var grid := Vector2i(cell % MonitorFace.GRID.x, cell / MonitorFace.GRID.x)
		var at := grid * MonitorFrightCells.CELL + MonitorFrightCells.AT
		var row: String = MonitorFrightCells.FACES[i][0]
		for x: int in row.length():
			assert_eq(img.get_pixelv(at + Vector2i(x, 0)).r > 0.5, row[x] == "#")


func test_the_face_comes_and_goes() -> void:
	var body := _body()
	assert_true(not _cell(body).begins_with("angst"))
	body.react(CitizenReact.HOP, 0.0)
	assert_true(_cell(body).begins_with("angst"), "on the screen material")
	body.react(CitizenReact.ROLL, 0.0)
	assert_true(_cell(body).begins_with("angst"))
	body.react(CitizenReact.NONE, 0.0)
	assert_eq(_cell(body), "neutral")
	body.set_meta(&"ko", true)
	body.react(CitizenReact.SCARED, 0.0)
	assert_eq(_cell(body), "neutral", "knocked out shows K.O. only")
	body.free()


func _cell(body: CitizenBody) -> String:
	var head: MeshInstance3D = body._v2._head
	return MonitorFace.CELLS[int(head.get_instance_shader_parameter("zelle"))]


func test_guests_get_every_way_of_dodging() -> void:
	for code: int in CODES:
		assert_eq(int(CitizenReact.from_byte(code | 3 << 5).x), code)
		assert_true(CitizenReact.frightened(code))
		assert_eq(CitizenReact.head_turn(code, 1.0), 0.0)


func test_every_dodge_clip_exists() -> void:
	var body := _body()
	var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for code: int in CitizenReact.DODGE_CLIPS:
		var clip: String = CitizenReact.DODGE_CLIPS[code][0]
		assert_true(player.has_animation(clip), clip)
		body.react(code, 0.0)
		body.animate(0.01, 0.0, false)
		assert_eq(String(player.assigned_animation), clip)
	body.free()


func test_blow_actions_exist_for_mouse_and_pad() -> void:
	for action: StringName in [&"avatar_punch", &"avatar_shove"]:
		assert_true(InputMap.has_action(action))
		assert_eq(InputMap.action_get_events(action).size(), 2, action)
