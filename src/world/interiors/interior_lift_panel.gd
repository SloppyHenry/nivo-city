class_name InteriorLiftPanel
extends Node3D
## Keypad on the cabin wall. [method open] switches to a
## close-up camera in front of the keypad; choose with arrow keys + Enter or mouse click,
## Esc/F closes ([method handle_input], called by the owner). Reports the
## choice upward ([signal floor_chosen]); the
## [InteriorStreamer] does the ride. Lives cabin local, front +Z.

signal floor_chosen(floor_index: int)
signal closed
## Key W: to your own apartment ([method build] with [param home]).
signal home_chosen

## Columns of keys; high towers get a wider pad so it stays inside the cabin.
const MIN_COLUMNS := 4
const KEY := 0.058
const GAP := 0.014
const MARGIN := 0.04
## Display on top (height) and distance of the close-up camera in front of the keypad (m).
const DISPLAY := 0.07
const CAM_DIST := 0.62

var floors := 1
var columns := MIN_COLUMNS
var selected := 0
var is_open := false
var _keys: Array[MeshInstance3D] = []
var _display: Label3D = null
var _camera: Camera3D = null
var _previous: Camera3D = null
var _current := 0
var _target := -1


func build(floor_count: int, home := false) -> void:
	floors = maxi(floor_count, 1)
	var keys := floors + int(home)
	columns = maxi(MIN_COLUMNS, ceili(sqrt(float(keys))))
	var rows := ceili(float(keys) / columns)
	var size := Vector2(
		columns * (KEY + GAP) - GAP + 2 * MARGIN, rows * (KEY + GAP) - GAP + 2 * MARGIN + DISPLAY
	)
	add_child(
		_box(Vector3(size.x, size.y, 0.02), Vector3(0, 0, -0.01), NeonPalette.METAL_DARK, 0.0)
	)
	for i: int in keys:
		var col := i % columns
		var row := i / columns
		var p := Vector3(
			-size.x / 2 + MARGIN + KEY / 2 + col * (KEY + GAP),
			-size.y / 2 + MARGIN + KEY / 2 + row * (KEY + GAP),
			0.006
		)
		var key := _box(Vector3(KEY, KEY, 0.012), p, NeonPalette.METAL, 0.0)
		key.add_child(_label(_name_of(i), Vector3(0, 0, 0.008), 40))
		add_child(key)
		_keys.append(key)
	_display = _label("", Vector3(0, size.y / 2 - DISPLAY / 2 - 0.01, 0.004), 56)
	add_child(_display)
	_camera = Camera3D.new()
	_camera.fov = 2.0 * rad_to_deg(atan(size.y * 0.62 / CAM_DIST))
	_camera.near = 0.02
	_camera.position = Vector3(0, 0, CAM_DIST)
	add_child(_camera)
	_refresh()


## Cabin state: [current] floor, [target] destination of the ride (-1 = standing).
func set_state(current: int, target: int) -> void:
	_current = current
	_target = target
	_refresh()


func target_floor() -> int:
	return _target


## [view]: the viewport that shows the image (e.g. the pixel SubViewport);
## the close-up camera moves there, otherwise it would stay invisible.
func open(view: Viewport = null) -> void:
	var target := view if view != null else get_viewport()
	_previous = target.get_camera_3d()
	var xf := _camera.global_transform
	_camera.reparent(target, false)
	_camera.global_transform = xf
	selected = _current
	is_open = true
	_camera.current = true
	_refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_camera.reparent(self, false)
	_camera.transform = Transform3D(Basis(), Vector3(0, 0, CAM_DIST))
	if _previous != null and is_instance_valid(_previous):
		_previous.current = true
	closed.emit()


## Auswahl verschieben (Spalten/Reihen, Reihe 0 unten).
func move(dx: int, dy: int) -> void:
	selected = clampi(selected + dx + dy * columns, 0, _keys.size() - 1)
	_refresh()


func press() -> void:
	if selected >= floors:
		home_chosen.emit()
	else:
		floor_chosen.emit(selected)


func has_home() -> bool:
	return _keys.size() > floors


func _name_of(i: int) -> String:
	if i >= floors:
		return "W"
	return "EG" if i == 0 else str(i)


## Key under screen point [screen] of the close-up camera, otherwise -1.
func key_at(screen: Vector2) -> int:
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	var plane := Plane(global_basis.z, global_position)
	var hit: Variant = plane.intersects_ray(from, dir)
	if hit == null:
		return -1
	var local := to_local(hit as Vector3)
	for i: int in _keys.size():
		var k := _keys[i].position
		if absf(local.x - k.x) <= KEY / 2 and absf(local.y - k.y) <= KEY / 2:
			return i
	return -1


## Mouse position of [event] in pixels of [view] (the pixel viewport is
## smaller than the window); without a mouse (0, 0).
static func view_point(view: Viewport, event: InputEvent) -> Vector2:
	var mouse := event as InputEventMouse
	if mouse == null or not view is SubViewport:
		return Vector2.ZERO
	var window := view.get_tree().root.get_visible_rect().size
	return mouse.position * Vector2((view as SubViewport).size) / window


## Input while open; true = consumed. [view_pos]: mouse position in the
## 3D viewport (the owner converts it from window coordinates).
func handle_input(event: InputEvent, view_pos := Vector2.ZERO) -> bool:
	if not is_open:
		return false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_LEFT, KEY_A:
				move(-1, 0)
			KEY_RIGHT, KEY_D:
				move(1, 0)
			KEY_UP, KEY_W:
				move(0, 1)
			KEY_DOWN, KEY_S:
				move(0, -1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				press()
			KEY_ESCAPE, KEY_F:
				close()
		return true
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		_pad(pad.button_index)
		return true
	if event.is_action_pressed("interact"):
		close()
		return true
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var i := key_at(view_pos)
		if i >= 0:
			selected = i
			press()
		return true
	return false


func _pad(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_DPAD_LEFT:
			move(-1, 0)
		JOY_BUTTON_DPAD_RIGHT:
			move(1, 0)
		JOY_BUTTON_DPAD_UP:
			move(0, 1)
		JOY_BUTTON_DPAD_DOWN:
			move(0, -1)
		JOY_BUTTON_A:
			press()
		JOY_BUTTON_B, JOY_BUTTON_X:
			close()


## Colors: target orange, current floor green, selection pink, W yellow, otherwise cyan.
func _refresh() -> void:
	for i: int in _keys.size():
		var c := NeonPalette.NEON_YELLOW if i >= floors else NeonPalette.NEON_CYAN
		var glow := 0.15
		if i == _target:
			c = NeonPalette.NEON_ORANGE
			glow = 1.2
		elif i == _current:
			c = NeonPalette.NEON_GREEN
			glow = 0.8
		if is_open and i == selected:
			c = NeonPalette.NEON_PINK
			glow = 1.4
		(_keys[i].get_child(0) as Label3D).modulate = c
		_keys[i].material_override = _material(NeonPalette.METAL, c, glow * 0.35)
	if _display != null:
		var here := "EG" if _current == 0 else str(_current)
		_display.text = (
			here if _target < 0 else "%s → %s" % [here, "EG" if _target == 0 else str(_target)]
		)
		_display.modulate = NeonPalette.NEON_ORANGE if _target >= 0 else NeonPalette.NEON_GREEN


static func _box(size: Vector3, pos: Vector3, color: Color, glow: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = _material(color, color, glow)
	return mi


static func _material(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	# Unlit: the cabin light right next to it turned the keypad white.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = albedo.lerp(emission, minf(energy, 1.0) * 0.5)
	mat.emission_enabled = false
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat


static func _label(text: String, pos: Vector3, font_size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = 0.0005
	l.position = pos
	l.outline_size = 0
	l.modulate = NeonPalette.NEON_CYAN
	return l
