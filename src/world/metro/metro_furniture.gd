class_name MetroFurniture
extends Node3D
## What hangs over the platforms: a clock with the game time and a board with the next trains
## (the times come from the timetable in Rust, `waits`).

const MODEL := "res://assets/models/bahnmoebel/%s.glb"
## Where they hang: across from the middle and below the ceiling (m), along the hall (share).
const ACROSS := 5.0
const HANG := 4.2
const CLOCK_AT := -0.2
const BOARD_AT := 0.15
## Full model up to here (m), the coarse one beyond.
const NEAR := 20.0
## Middle of the clock face below the mounting point, and how much larger than a wall clock.
const FACE := Vector3(-0.012, -0.825, -0.097)
const HAND_SCALE := 1.7
## Rows of the board below the mounting point, its face from the middle (m).
const ROW_Y := -0.82
const ROW_STEP := 0.17
const SCREEN_Z := 0.156
## Painted lines of the model that give way to the real ones.
const PAINTED: Array[String] = ["vx_neon_ffc45a", "vx_cb6550", "vx_4f7fa6", "vx_d8cdb8"]
const SCREEN := "vx_26343f"

## Game or server seconds the trains run by.
var now := Callable()
var _hall_id := 0
var _lines: Array = []
var _names: Dictionary = {}
## Per platform side the labels of its board (both faces).
var _boards: Dictionary[float, Array] = {}
var _until := 0.0


static func create(hall: MetroLayout.Hall, layout: MetroLayout, clock: Callable) -> MetroFurniture:
	var out := MetroFurniture.new()
	out.name = "Bahnsteig"
	out.now = clock
	out._hall_id = hall.id
	out._lines = layout.lines
	for h: MetroLayout.Hall in layout.halls:
		out._names[h.id] = h.name
	for side: float in [-1.0, 1.0]:
		out._hang_clock(Vector3(side * ACROSS, HANG, CLOCK_AT * hall.length))
		out._hang_board(side, Vector3(side * ACROSS, HANG, BOARD_AT * hall.length))
	return out


## Rows "line → last station   wait" for the platform on [param side] of station [param station];
## [param waits] holds the seconds per place of each line's `calls`, in their order.
static func rows(
	lines: Array, waits: Array, station: int, side: float, names: Dictionary
) -> PackedStringArray:
	var out := PackedStringArray()
	for n: int in lines.size():
		var line: MetroLayout.Line = lines[n]
		var secs: PackedFloat64Array = waits[n]
		for i: int in secs.size():
			if int(line.calls[i * 3]) != station or line.calls[i * 3 + 1] != side:
				continue
			var to: String = names.get(int(line.calls[i * 3 + 2]), "")
			var wait := "jetzt" if secs[i] <= 0.0 else "%d min" % ceili(secs[i] / 60.0)
			out.append("%s → %s   %s" % [line.name, to, wait])
	return out


func _process(delta: float) -> void:
	_until -= delta
	if _until > 0.0 or not is_visible_in_tree() or not now.is_valid():
		return
	_until = 1.0
	var at := float(now.call())
	var waits: Array = _lines.map(
		func(l: MetroLayout.Line) -> PackedFloat64Array: return l.native.call(&"waits", l.id, at)
	)
	for side: float in _boards:
		var text := rows(_lines, waits, _hall_id, side, _names)
		for label: Label3D in _boards[side]:
			label.text = "\n".join(text.slice(0, 2))


func _model(piece: String, at: Vector3) -> Node3D:
	var model := (load(MODEL % piece) as PackedScene).instantiate() as Node3D
	model.position = at
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).ends_with("_fern"):
			mesh.visibility_range_begin = NEAR
		else:
			mesh.visibility_range_end = NEAR
	add_child(model)
	return model


func _hang_clock(at: Vector3) -> void:
	_model("bahnsteiguhr", at)
	# One pair of hands for each face.
	for turn: float in [0.0, PI]:
		var hands := ClockHands.of("bahnsteiguhr")
		var face := Vector3(FACE.x, FACE.y, FACE.z if turn == 0.0 else -FACE.z)
		hands.transform = Transform3D(
			Basis(Vector3.UP, turn).scaled(Vector3.ONE * HAND_SCALE), at + face
		)
		add_child(hands)


func _hang_board(side: float, at: Vector3) -> void:
	var model := _model("bahnsteiganzeige", at)
	_blank(model)
	var labels: Array[Label3D] = []
	for turn: float in [0.0, PI]:
		var label := Label3D.new()
		label.font = UiFonts.mono()
		label.font_size = 40
		label.pixel_size = 0.0022
		label.outline_size = 0
		label.line_spacing = 14.0
		label.modulate = NeonPalette.SNOW
		label.shaded = false
		label.visibility_range_end = NEAR
		label.position = (
			at + Vector3(0.0, ROW_Y - ROW_STEP * 0.5, SCREEN_Z * (1.0 if turn == 0.0 else -1.0))
		)
		label.rotation.y = turn
		add_child(label)
		labels.append(label)
	_boards[side] = labels


## Paints over the model's drawn lines with the colour of its screen.
static func _blank(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var dark: Material = null
		for i: int in mesh.mesh.get_surface_count():
			if mesh.mesh.surface_get_material(i).resource_name == SCREEN:
				dark = mesh.mesh.surface_get_material(i)
		for i: int in mesh.mesh.get_surface_count():
			if dark != null and mesh.mesh.surface_get_material(i).resource_name in PAINTED:
				mesh.set_surface_override_material(i, dark)
