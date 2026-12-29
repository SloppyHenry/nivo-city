class_name InteriorLiftPanel
extends Node3D
## Keypad on the cabin wall. [method open] switches to a
## close-up camera in front of the keypad; choose with arrow keys + Enter or mouse click,
## Esc/F closes, digit keys ride directly, the mouse hovers/clicks ([method handle_input], called by the owner). Reports the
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
## Room on the cabin wall (width along the wall, height, m): between door jamb and the
## neon cube, below the ceiling. Larger keypads are scaled down to fit inside.
const MAX_SIZE := Vector2(0.46, 0.78)

var floors := 1
## Tall towers: first a key per ten floors ("40–49"), then that group's floors.
var grouped := false
var columns := MIN_COLUMNS
var selected := 0
var is_open := false
var _keys: Array[MeshInstance3D] = []
var _display: Label3D = null
var _camera: Camera3D = null
var _previous: Camera3D = null
var _current := 0
var _target := -1
## Typed digits for floors above 9 (e.g. "1" then "2" = 12).
var _typed := ""
var _typed_at := 0

## Looks per building kind ([member InteriorCatalog.ARTS]); unknown kinds use "".
## frame/plate: body colors, rim: glowing border, key: key color, text: idle label,
## round: round keys, font: label size, title: line above the display.
const STYLES := {
	"":
	{
		"frame": Color("1b1f2a"),
		"plate": Color("252b38"),
		"rim": NeonPalette.NEON_CYAN,
		"key": Color("323a4a"),
		"text": NeonPalette.NEON_CYAN,
		"round": false,
		"title": "LIFT",
	},
	"wohnhaus":
	{
		"frame": Color("3a2a1c"),
		"plate": Color("c9a46a"),
		"rim": Color("ffc978"),
		"key": Color("e8d5ae"),
		"text": Color("4a2f14"),
		"round": true,
		"title": "AUFZUG",
	},
	"wohnung":
	{
		"frame": Color("3a2a1c"),
		"plate": Color("c9a46a"),
		"rim": Color("ffc978"),
		"key": Color("e8d5ae"),
		"text": Color("4a2f14"),
		"round": true,
		"title": "AUFZUG",
	},
	"laden":
	{
		"frame": Color("1c0d24"),
		"plate": Color("2b1238"),
		"rim": NeonPalette.NEON_PINK,
		"key": Color("3d1a4f"),
		"text": NeonPalette.NEON_PINK,
		"round": true,
		"title": "SHOP·LIFT",
	},
	"lokal":
	{
		"frame": Color("240f0a"),
		"plate": Color("3a1a10"),
		"rim": NeonPalette.NEON_ORANGE,
		"key": Color("4d2416"),
		"text": NeonPalette.NEON_YELLOW,
		"round": true,
		"title": "LIFT",
	},
	"dienst":
	{
		"frame": Color("cfd6e0"),
		"plate": Color("eef2f6"),
		"rim": NeonPalette.NEON_CYAN,
		"key": Color("ffffff"),
		"text": Color("1d3b5c"),
		"round": false,
		"title": "ETAGE",
	},
	"gefaengnis":
	{
		"frame": Color("2a2a26"),
		"plate": Color("4a4a42"),
		"rim": Color("ffb000"),
		"key": Color("5c5c52"),
		"text": Color("ffb000"),
		"round": false,
		"title": "BLOCK",
	},
}
## Border around the plate and depth of the keys (m).
const BEZEL := 0.012
const KEY_DEPTH := 0.01

## From this many floors the keypad switches to groups of [constant GROUP] floors.
const GROUP_FROM := 60
const GROUP := 10
enum Kind { FLOOR, HOME, GROUP, BACK, NONE }

static var _discs: Dictionary[Vector2, Mesh] = {}

var style: Dictionary = STYLES[""]
var _home := false
## Shown group in grouped mode, -1 = the group overview.
var _page := -1
var _caps: Array[MeshInstance3D] = []


func build(floor_count: int, home := false, art := "") -> void:
	style = STYLES.get(art, STYLES[""])
	floors = maxi(floor_count, 1)
	_home = home
	grouped = floors > GROUP_FROM
	var keys := floors + int(home)
	if grouped:
		keys = maxi(ceili(float(floors) / GROUP) + int(home), GROUP + 1)
	# Columns follow the wall's aspect (taller than wide), so the keys stay as large as possible.
	columns = maxi(MIN_COLUMNS, ceili(sqrt(float(keys) * MAX_SIZE.x / MAX_SIZE.y)))
	var rows := ceili(float(keys) / columns)
	var size := Vector2(
		columns * (KEY + GAP) - GAP + 2 * MARGIN, rows * (KEY + GAP) - GAP + 2 * MARGIN + DISPLAY
	)
	# Scale the whole keypad down so it always fits on the wall (outer rim included).
	var outer := size + Vector2.ONE * BEZEL * 3.6
	var fit := minf(1.0, minf(MAX_SIZE.x / outer.x, MAX_SIZE.y / outer.y))
	scale = Vector3.ONE * fit
	var rim: Color = style["rim"]
	# Glowing border, frame, inner plate.
	add_child(
		_box(
			Vector3(size.x + BEZEL * 3.6, size.y + BEZEL * 3.6, 0.016),
			Vector3(0, 0, -0.016),
			rim,
			0.9
		)
	)
	add_child(
		_box(
			Vector3(size.x + BEZEL * 2, size.y + BEZEL * 2, 0.024),
			Vector3(0, 0, -0.01),
			style["frame"],
			0.0
		)
	)
	add_child(_box(Vector3(size.x, size.y, 0.004), Vector3(0, 0, 0.003), style["plate"], 0.0))
	# Recessed display with a title above it.
	var screen_y := size.y / 2 - DISPLAY / 2 - 0.008
	add_child(
		_box(
			Vector3(size.x - MARGIN, DISPLAY - 0.012, 0.004),
			Vector3(0, screen_y, 0.0055),
			Color("05070b"),
			0.0
		)
	)
	var title := _label(
		str(style["title"]),
		Vector3(-size.x / 2 + MARGIN * 0.75, screen_y + DISPLAY * 0.3, 0.008),
		30
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.modulate = rim
	add_child(title)
	for i: int in keys:
		var col := i % columns
		var row := i / columns
		var p := Vector3(
			-size.x / 2 + MARGIN + KEY / 2 + col * (KEY + GAP),
			-size.y / 2 + MARGIN + KEY / 2 + row * (KEY + GAP),
			0.006
		)
		# Key anchor (no mesh of its own): label first, then the cap, then a dark socket.
		var key := MeshInstance3D.new()
		key.position = p
		key.add_child(_label("", Vector3(0, 0, KEY_DEPTH + 0.002), 44))
		var cap := MeshInstance3D.new()
		var socket := MeshInstance3D.new()
		if style["round"]:
			cap.mesh = _disc(KEY * 0.46, KEY_DEPTH)
			socket.mesh = _disc(KEY * 0.52, 0.004)
		else:
			var b := BoxMesh.new()
			b.size = Vector3(KEY * 0.9, KEY * 0.9, KEY_DEPTH)
			cap.mesh = b
			var sb := BoxMesh.new()
			sb.size = Vector3(KEY, KEY, 0.004)
			socket.mesh = sb
		cap.position.z = KEY_DEPTH / 2
		socket.material_override = _material(Color("05070b"), Color.BLACK, 0.0)
		key.add_child(cap)
		key.add_child(socket)
		add_child(key)
		_keys.append(key)
		_caps.append(cap)
	_display = _label("", Vector3(0, screen_y - DISPLAY * 0.08, 0.008), 60)
	add_child(_display)
	_camera = Camera3D.new()
	_camera.fov = 2.0 * rad_to_deg(atan((size.y + BEZEL * 3) * 0.62 / CAM_DIST))
	_camera.near = 0.02
	_camera.position = Vector3(0, 0, CAM_DIST)
	add_child(_camera)
	_refresh()


## Cylinder facing +Z (round key or socket), one mesh for all keys of that size: a tall house has
## over a hundred keys, and a mesh for each stopped the picture while one walked past.
static func _disc(radius: float, depth: float) -> Mesh:
	var size := Vector2(radius, depth)
	if not _discs.has(size):
		_discs[size] = _turned_cylinder(radius, depth)
	return _discs[size]


static func _turned_cylinder(radius: float, depth: float) -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = depth
	c.radial_segments = 24
	c.rings = 1
	# Bake the rotation into the mesh so children stay upright.
	var st := SurfaceTool.new()
	st.append_from(c, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO))
	return st.commit()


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
	# Without the keypad's scale (a scaled camera distorts); the distance shrinks with it.
	_camera.global_transform = xf.orthonormalized()
	_page = -1
	selected = _current / GROUP if grouped else _current
	is_open = true
	_camera.current = true
	_refresh()


func _init() -> void:
	add_to_group(EscapeChain.GROUP)


## Esc / pad B while open: closes ([EscapeChain]).
func escape_close() -> bool:
	if not is_open:
		return false
	close()
	return true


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
	var next := clampi(selected + dx + dy * columns, 0, _keys.size() - 1)
	if _value(next).x != Kind.NONE:
		selected = next
	_refresh()


func press() -> void:
	var v := _value(selected)
	match v.x:
		Kind.FLOOR:
			floor_chosen.emit(v.y)
		Kind.HOME:
			home_chosen.emit()
		Kind.GROUP:
			_page = v.y
			var inside := _current - _page * GROUP
			selected = inside if inside >= 0 and inside < GROUP else 0
			_refresh()
		Kind.BACK:
			selected = _page
			_page = -1
			_refresh()


## Rides to floor [f] directly, whatever the keypad shows ([member floors] = key W).
func choose(f: int) -> void:
	if f >= floors:
		home_chosen.emit()
	else:
		floor_chosen.emit(f)


func has_home() -> bool:
	return _home


## What key [i] does right now: Vector2i(Kind, floor or group).
func _value(i: int) -> Vector2i:
	if not grouped:
		return Vector2i(Kind.FLOOR, i) if i < floors else Vector2i(Kind.HOME, 0)
	if _page < 0:
		var groups := ceili(float(floors) / GROUP)
		if i < groups:
			return Vector2i(Kind.GROUP, i)
		return Vector2i(Kind.HOME, 0) if i == groups and _home else Vector2i(Kind.NONE, 0)
	if i < GROUP and _page * GROUP + i < floors:
		return Vector2i(Kind.FLOOR, _page * GROUP + i)
	return Vector2i(Kind.BACK, 0) if i == GROUP else Vector2i(Kind.NONE, 0)


static func _floor_name(f: int) -> String:
	return "EG" if f == 0 else str(f)


func _name_of(i: int) -> String:
	var v := _value(i)
	match v.x:
		Kind.FLOOR:
			return _floor_name(v.y)
		Kind.HOME:
			return "W"
		Kind.GROUP:
			var last := mini(v.y * GROUP + GROUP - 1, floors - 1)
			return "%s\n–%d" % [_floor_name(v.y * GROUP), last]
		Kind.BACK:
			return "←"
	return ""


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
		if not _keys[i].visible:
			continue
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
		if _digit(key.keycode):
			return true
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
		_pad(PadBinds.logical(pad.button_index) as JoyButton)
		return true
	if event.is_action_pressed("interact"):
		close()
		return true
	var hover := event as InputEventMouseMotion
	if hover != null:
		var h := key_at(view_pos)
		if h >= 0 and h != selected:
			selected = h
			_refresh()
		return true
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var i := key_at(view_pos)
		if i >= 0:
			selected = i
			press()
		return true
	return false


## Digit keys choose a floor directly: 0 or E = ground floor, H = home key W.
## Two digits within a second form one number when the building is that tall.
func _digit(code: Key) -> bool:
	if code == KEY_E:
		_typed = ""
		choose(0)
		return true
	if code == KEY_H and has_home():
		_typed = ""
		choose(floors)
		return true
	var d := -1
	if code >= KEY_0 and code <= KEY_9:
		d = code - KEY_0
	elif code >= KEY_KP_0 and code <= KEY_KP_9:
		d = code - KEY_KP_0
	if d < 0:
		return false
	var now := Time.get_ticks_msec()
	var typed := _typed + str(d) if now - _typed_at < 1000 else str(d)
	if int(typed) >= floors:
		typed = str(d)
	_typed_at = now
	_typed = typed
	var f := int(typed)
	if f >= floors:
		_typed = ""
		return true
	# Another digit could still form a valid floor: wait briefly for it.
	if f > 0 and f * 10 < floors:
		if not grouped:
			selected = f
			_refresh()
		get_tree().create_timer(0.8).timeout.connect(_commit_typed.bind(typed))
		return true
	_typed = ""
	choose(f)
	return true


func _commit_typed(digits: String) -> void:
	if is_open and _typed == digits:
		_typed = ""
		choose(int(digits))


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


## Colors: target orange, current floor green, selection pink (or the style's rim),
## W yellow, otherwise the style's key color; pressed-looking keys sit deeper.
func _refresh() -> void:
	var base: Color = style["key"]
	var idle: Color = style["text"]
	for i: int in _keys.size():
		var v := _value(i)
		_keys[i].visible = v.x != Kind.NONE
		(_keys[i].get_child(0) as Label3D).text = _name_of(i)
		(_keys[i].get_child(0) as Label3D).font_size = 28 if v.x == Kind.GROUP else 44
		var c: Color = NeonPalette.NEON_YELLOW if v.x == Kind.HOME else idle
		var glow := 0.0
		var depth := 0.0
		# Group keys light up for the group holding the target or the current floor.
		var at := v.y if v.x == Kind.FLOOR else -1
		if v.x == Kind.GROUP:
			if _target >= 0 and _target / GROUP == v.y:
				at = _target
			elif _current / GROUP == v.y:
				at = _current
		if at >= 0 and at == _target:
			c = NeonPalette.NEON_ORANGE
			glow = 1.0
			depth = -KEY_DEPTH * 0.5
		elif at >= 0 and at == _current:
			c = NeonPalette.NEON_GREEN
			glow = 0.6
		if is_open and i == selected:
			c = (
				NeonPalette.NEON_PINK
				if style["rim"] != NeonPalette.NEON_PINK
				else NeonPalette.NEON_CYAN
			)
			glow = 1.2
		var label := _keys[i].get_child(0) as Label3D
		# Light keys: a glowing label would vanish, so the label stays dark and the cap glows.
		label.modulate = c if glow > 0.0 and base.get_luminance() < 0.5 else idle
		label.position.z = KEY_DEPTH + 0.002 + depth
		_caps[i].position.z = KEY_DEPTH / 2 + depth
		_caps[i].material_override = _material(base, c, glow * 0.5)
	if _display != null:
		var here := "EG" if _current == 0 else str(_current)
		var arrow := ""
		if _target >= 0:
			arrow = "↑ " if _target > _current else "↓ "
		_display.text = (
			here
			if _target < 0
			else "%s%s → %s" % [arrow, here, "EG" if _target == 0 else str(_target)]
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
