class_name MetroStation
extends Node3D
## One station below the street: modules, stairs, closed shafts, lights, names and collision.
## Only the stairs with their railing ([member mouths]) are seen from the street.

const LIGHT_RANGE := 11.0
const LIGHT_ENERGY := 1.0
## Half width and height in which the light of the station is even (m).
const GLOW_ROOM := Vector2(12.0, 6.0)
## Lights hang this far beside the axis and above the rail (m).
const LIGHT_AT := Vector2(5.4, 4.2)
## Slabs over unused shafts: size, height above the rail, place of the lift in its module (m).
const STAIR_SLAB := Vector3(2.6, 0.2, 7.6)
const LIFT_SLAB := Vector3(2.7, 0.2, 2.6)
const LIFT_AT := Vector2(9.45, 6.25)
const SLAB_Y := 5.05
## Closed lift doors: middle beside the axis and along the module, size (m).
const LIFT_DOOR := Vector2(8.25, 6.25)
const LIFT_DOOR_SIZE := Vector3(0.12, 2.4, 1.5)
## Name boards per module side: beside the axis and above the rail (m).
const BOARD_AT := Vector2(7.04, 2.45)
## Direction signs: width, upper edge beside the axis and above the rail (m).
const SIGN_WIDTH := 3.0
const SIGN_AT := Vector2(5.4, 3.9)
## Ceiling above the platforms (m above the rail).
const CEILING := 5.2

var hall: MetroLayout.Hall
var mouths := Node3D.new()
var inside := Node3D.new()
var _body := StaticBody3D.new()
var _glow := ReflectionProbe.new()


static func create(p_hall: MetroLayout.Hall, layout: MetroLayout, color: Color) -> MetroStation:
	var out := MetroStation.new()
	out.name = "Bahnhof_%d" % p_hall.id
	out.hall = p_hall
	out.transform = p_hall.xf
	out.add_child(out.inside)
	out.add_child(out.mouths)
	out.add_child(out._body)
	out._build_modules(color)
	out._build_bed(layout)
	out._build_glow()
	for side: float in [-1.0, 1.0]:
		out._build_signs(side, layout.signs(p_hall.id, side))
	var line := layout.line_at(p_hall.id)
	for s: MetroLayout.Shaft in layout.shafts:
		if s.station == p_hall.id:
			var side := signf((out.transform.affine_inverse() * s.xf.origin).x)
			out._build_shaft(s, color, layout.signs(p_hall.id, side), line)
	return out


## Puts all entrances on the ground beside the streets [param road] and closes the edges of the
## pavement around them.
func settle(road: RoadHeight) -> void:
	for mouth: Node in mouths.get_children():
		if mouth is MetroMouth:
			(mouth as MetroMouth).settle(road)


func _build_modules(color: Color) -> void:
	var n := roundi(hall.length / MetroKit.MODULE)
	for i: int in n:
		var ends := i == 0 or i == n - 1
		var turn := Basis(Vector3.UP, PI) if i == n - 1 else Basis.IDENTITY
		var z := (i + 0.5) * MetroKit.MODULE - hall.length * 0.5
		var xf := Transform3D(turn, Vector3(0.0, 0.0, z))
		var kind := "kopf" if ends else "mittel"
		var mesh := MetroKit.module(kind, hall.wall, color)
		_show(inside, mesh, xf)
		_solid(MetroKit.shape(mesh), xf)
		for side: float in [-1.0, 1.0]:
			_light(xf * Vector3(side * LIGHT_AT.x, LIGHT_AT.y, 0.0))
			_board(xf * Vector3(side * BOARD_AT.x, BOARD_AT.y, -4.0 if ends else 0.0))
		if ends:
			_close_lifts(xf)


## Rails, ballast and pillars; Rust lays them in the world like those of the tunnels.
func _build_bed(layout: MetroLayout) -> void:
	var parts: Array = layout.native.call(&"bed", hall.id)
	var mi := MetroTunnels.picture(parts)
	mi.transform = hall.xf.affine_inverse()
	mi.set_instance_shader_parameter(&"whole", hall.length)
	mi.set_instance_shader_parameter(&"station", 1.0)
	inside.add_child(mi)
	_solid(InteriorCollision.shape(parts[0]), mi.transform)


## The even light of the station as a field that fades out through both openings, for all that
## is there or passes. It mirrors nothing (no layer is drawn into it).
func _build_glow() -> void:
	var room := Vector3(GLOW_ROOM.x, GLOW_ROOM.y, hall.length * 0.5 - MetroLight.INWARDS)
	var fade := MetroLight.SPILL + MetroLight.INWARDS
	_glow.size = 2.0 * (room + Vector3.ONE * fade)
	_glow.blend_distance = fade
	_glow.interior = true
	_glow.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_glow.ambient_color = NeonPalette.LAMP_SOFT
	_glow.ambient_color_energy = MetroLight.AMBIENT
	_glow.cull_mask = 0
	_glow.visible = false
	inside.add_child(_glow)


## Only while the figure is down here ([method MetroLight.is_steady]), else the street above
## would be lit as well.
func set_glow(on: bool) -> void:
	_glow.visible = on


## Hanging direction signs above platform [param side].
func _build_signs(side: float, rows: PackedStringArray) -> void:
	var n := roundi(hall.length / MetroKit.MODULE)
	for i: int in range(1, n):
		var board := MetroSign.create(rows, SIGN_WIDTH, CEILING - SIGN_AT.y)
		var z := i * MetroKit.MODULE - hall.length * 0.5
		board.position = Vector3(side * SIGN_AT.x, SIGN_AT.y, z)
		inside.add_child(board)


## Nobody uses the lifts yet: slab above, closed doors in front.
func _close_lifts(xf: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		var over := xf * Vector3(side * LIFT_AT.x, SLAB_Y, LIFT_AT.y)
		_box(LIFT_SLAB, Transform3D(Basis.IDENTITY, over), NeonPalette.METAL_DARK)
		var at := xf * Vector3(side * LIFT_DOOR.x, 0.0, LIFT_DOOR.y)
		at.y = MetroLayout.PLATFORM + LIFT_DOOR_SIZE.y * 0.5
		_box(LIFT_DOOR_SIZE, Transform3D(Basis.IDENTITY, at), NeonPalette.METAL)


func _build_shaft(
	s: MetroLayout.Shaft, color: Color, rows: PackedStringArray, line: String
) -> void:
	var local := transform.affine_inverse() * s.xf
	if not s.used:
		var at := Vector3(local.origin.x, SLAB_Y, local.origin.z)
		_box(STAIR_SLAB, Transform3D(local.basis, at), NeonPalette.METAL_DARK)
		return
	var stairs := MetroKit.mesh("treppe_fest")
	_show(mouths, stairs, local)
	_solid(MetroKit.shape(stairs), local)
	var mouth := MetroMouth.create(s, color, rows, hall.name, line)
	mouth.transform = local
	mouths.add_child(mouth)


func _box(size: Vector3, xf: Transform3D, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	_show(inside, box, xf)
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(shape, xf)


func _show(parent: Node3D, mesh: Mesh, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _solid(shape: Shape3D, xf: Transform3D) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = xf
	_body.add_child(c)


func _light(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = NeonPalette.WINDOW_WARM
	light.light_energy = LIGHT_ENERGY
	light.omni_range = LIGHT_RANGE
	light.shadow_enabled = false
	inside.add_child(light)


## Name of the station on the wall field at [param at]; it faces the tracks. The last module is
## turned round, so only the place tells the side.
func _board(at: Vector3) -> void:
	var label := Label3D.new()
	label.text = hall.name.to_upper()
	label.font = UiFonts.mono()
	label.font_size = 48
	label.pixel_size = 0.0068
	label.outline_size = 0
	label.width = 430.0
	label.modulate = NeonPalette.SNOW
	label.shaded = false
	label.position = at
	label.rotation.y = -signf(at.x) * PI * 0.5
	inside.add_child(label)
