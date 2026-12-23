class_name MetroMouth
extends Node3D
## Entrance on the pavement: railing on three sides, a lit "U" and the floor right in front,
## on which figures step from the street onto the stairs. Its origin is the middle of the
## opening on the street, one walks in from -z.

const POST := 0.1
const SIGN_HEIGHT := 2.9
## The direction sign spans the back end of the opening (m).
const SIGN_WIDTH := 2.6
## Floor in front of the stairs (across, along) in m; it lies in the pavement.
const FLOOR := Vector2(4.0, 3.0)
const FLOOR_THICK := 0.3


## [param rows] tell where the trains of the platform below go.
static func create(
	s: MetroLayout.Shaft, color: Color, rows: PackedStringArray, ground: Callable
) -> MetroMouth:
	var out := MetroMouth.new()
	var front := s.xf * Vector3(0.0, 0.0, -MetroLayout.OPENING.y * 0.5 - 1.0)
	var lift := 0.0
	if ground.is_valid():
		lift = float(ground.call(front.x, front.z)) - s.xf.origin.y
	out._build(color, lift)
	var board := MetroSign.create(rows, SIGN_WIDTH)
	board.position = Vector3(0.0, lift + SIGN_HEIGHT, MetroLayout.OPENING.y * 0.5)
	out.add_child(board)
	return out


func _build(color: Color, lift: float) -> void:
	var dark := _material(NeonPalette.METAL_DARK)
	var glow := _glow(color)
	var line := GroundOpenings.railing(Transform3D.IDENTITY)
	var body := StaticBody3D.new()
	add_child(body)
	for i: int in line.size() - 1:
		var a := line[i]
		var way := line[i + 1] - a
		var turn := Basis(Vector3.UP, atan2(way.x, way.z))
		var length := way.length()
		var middle := a + way * 0.5
		var foot := Vector3(GroundOpenings.RAIL_HALF * 2.0, 0.5, length)
		_box(foot, Transform3D(turn, middle + Vector3.UP * lift), dark)
		var top := Vector3(0.07, 0.07, length)
		var high := Vector3.UP * (lift + GroundOpenings.RAIL_HEIGHT)
		_box(top, Transform3D(turn, middle + high), glow)
		_box(top, Transform3D(turn, middle + high * 0.6), dark)
		var posts := maxi(roundi(length / 1.25), 1)
		for k: int in posts + 1:
			var at := a + way * (float(k) / posts) + Vector3.UP * (lift + 0.5)
			_box(Vector3(POST, GroundOpenings.RAIL_HEIGHT, POST), Transform3D(turn, at), dark)
		var wall := Vector3(GroundOpenings.RAIL_HALF * 2.0, 3.0, length)
		_solid(body, wall, Transform3D(turn, middle + Vector3.UP * (lift + 0.9)))
	var z := -(MetroLayout.OPENING.y + FLOOR.y) * 0.5
	var floor_at := Vector3(0.0, lift - FLOOR_THICK * 0.5, z)
	_solid(body, Vector3(FLOOR.x, FLOOR_THICK, FLOOR.y), Transform3D(Basis.IDENTITY, floor_at))
	_sign(line[3] + Vector3.UP * lift, color, dark)


## Lit "U" on a post beside the first step.
func _sign(at: Vector3, color: Color, dark: Material) -> void:
	_box(
		Vector3(POST, SIGN_HEIGHT, POST),
		Transform3D(Basis.IDENTITY, at + Vector3.UP * SIGN_HEIGHT * 0.5),
		dark
	)
	var middle := at + Vector3.UP * (SIGN_HEIGHT + 0.35)
	_box(Vector3(0.8, 0.8, 0.14), Transform3D(Basis.IDENTITY, middle), _glow(color, 0.9))
	for side: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "U"
		label.font = UiFonts.mono()
		label.font_size = 96
		label.pixel_size = 0.0075
		label.outline_size = 0
		label.modulate = NeonPalette.SNOW
		label.shaded = false
		label.position = middle + Vector3(0.0, 0.0, side * 0.08)
		label.rotation.y = 0.0 if side > 0.0 else PI
		add_child(label)


func _box(size: Vector3, xf: Transform3D, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.transform = xf
	add_child(mi)


func _solid(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = xf
	body.add_child(c)


static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


static func _glow(color: Color, energy := 1.4) -> StandardMaterial3D:
	var mat := _material(color)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
