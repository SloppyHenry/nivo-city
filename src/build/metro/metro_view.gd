class_name MetroView
extends Node3D
## Shows the subway being built: tunnels and stations below the city, bands and outlines on the
## street, and the marks on top ([MetroMarks]). Only pieces whose key changed get a new mesh.

## Every frame while the editor runs.
signal ticked(delta: float)

const RIBBON_HALF := 2.4
const RIBBON_Y := 0.14
const PLATE_Y := 0.18
const HALL_WIDTH := 16.4
## Dark rim around bands and outlines, so that they stand out on light streets (m).
const RIM := 1.1
const RIM_ALPHA := 0.8
## Time to go down or up again (s).
const GLIDE := 0.45
## Strength of the bands and outlines on the street, and what is left of them from below.
const BAND_ALPHA := 0.9
const PLATE_ALPHA := 0.6
const BELOW_ALPHA := 0.12
## Camera heights between which the glow grows, and its full strength.
const GLOW_FROM := 120.0
const GLOW_TO := 380.0
const GLOW := 0.75

var native: RefCounted
var marks := MetroMarks.new()
var traffic := MetroTraffic.new()
## 0 = street, 1 = below.
var depth := 0.0
var goal := 0.0
## Height of the camera (m): from far away the subway glows in the color of its line.
var height := 0.0
## `func(station: int) -> Color`: color of the line there, 0 = any track.
var color_of: Callable
## `func(station: int) -> String`: its walls.
var wall_of: Callable

var _color := NeonPalette.NEON_CYAN
var _pieces: Dictionary[int, Node3D] = {}
var _halls: Dictionary[int, Node3D] = {}
## Keys of the saved net; everything else is only shown.
var _saved: Dictionary[int, bool] = {}
var _veil := MetroLooks.veil()
var _solid := MetroLooks.xray()
var _ghost := MetroLooks.xray()
var _rim := MetroLooks.plate(NeonPalette.NIGHT_SKY, 12)
var _band := MetroLooks.plate(NeonPalette.NEON_CYAN, 13)
var _plate := MetroLooks.plate(NeonPalette.NEON_CYAN, 14)
## Outline of the station being placed: green, yellow or red.
var _wish := MetroLooks.plate(NeonPalette.NEON_GREEN, 15)


func _ready() -> void:
	name = "UBahnBau"
	add_child(_veil)
	add_child(marks)
	traffic.material_override = _solid
	add_child(traffic)
	_paint()
	_fade()


func _process(delta: float) -> void:
	ticked.emit(delta)
	if visible and not is_equal_approx(depth, goal):
		depth = move_toward(depth, goal, delta / GLIDE)
		_fade()


## Soft share of the way down.
func soft() -> float:
	return smoothstep(0.0, 1.0, depth)


func is_gliding() -> bool:
	return not is_equal_approx(depth, goal)


## Colors or walls changed: everything is built anew.
func repaint() -> void:
	for n: Node3D in _pieces.values() + _halls.values():
		n.queue_free()
	_pieces.clear()
	_halls.clear()
	_saved.clear()
	_paint()


## Shows [param state] of `MetroNative.refresh`; [param built]: nothing in it is only a wish.
## [param verdict] colors the station being placed.
func update(state: Dictionary, built: bool, verdict: Color) -> void:
	var keys: PackedInt64Array = state["keys"]
	var seen: Dictionary[int, bool] = {}
	if built:
		_saved.clear()
	for i: int in keys.size():
		seen[keys[i]] = true
		if built:
			_saved[keys[i]] = true
		if not _pieces.has(keys[i]):
			_pieces[keys[i]] = _piece(i)
		var tunnel := _pieces[keys[i]].get_child(0) as MeshInstance3D
		if tunnel.mesh == null and soft() > 0.02:
			tunnel.mesh = MetroLooks.mesh(
				native.call(&"tunnel", i, MetroLooks.tunnel_colors(_color))
			)
		tunnel.material_override = _solid if _saved.has(keys[i]) else _ghost
	for k: int in _pieces.keys():
		if not seen.has(k):
			_pieces[k].queue_free()
			_pieces.erase(k)
	var glow := GLOW * smoothstep(GLOW_FROM, GLOW_TO, height)
	_solid.set_shader_parameter(&"tint", Color(_color, glow))
	traffic.visible = built and soft() > 0.02
	_wish.albedo_color = Color(verdict, _wish.albedo_color.a)
	_update_halls(state["stations"] as PackedFloat64Array, built)


## Lets station [param id] settle into place.
func pop(id: int) -> void:
	if not _halls.has(id):
		return
	var n := _halls[id]
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	n.scale = Vector3(0.94, 1.0, 0.94)
	tw.tween_property(n, "scale", Vector3.ONE, 0.28)


func piece_count() -> int:
	return _pieces.size()


func hall_count() -> int:
	return _halls.size()


func _paint() -> void:
	_color = color_of.call(0) if color_of.is_valid() else NeonPalette.NEON_CYAN
	_ghost.set_shader_parameter(&"tint", Color(_color, 0.35))
	_band.albedo_color = Color(_color, _band.albedo_color.a)


func _fade() -> void:
	var t := soft()
	marks.depth = t
	_band.albedo_color.a = lerpf(BAND_ALPHA, BELOW_ALPHA, t)
	_rim.albedo_color.a = lerpf(RIM_ALPHA, 0.0, t)
	_plate.albedo_color.a = lerpf(PLATE_ALPHA, BELOW_ALPHA, t)
	_wish.albedo_color.a = lerpf(0.55, 0.3, t)
	_veil.visible = t > 0.02
	for m: ShaderMaterial in [_solid, _ghost, _veil.material_override]:
		m.set_shader_parameter(&"show", t)
	for n: Node3D in _pieces.values() + _halls.values():
		(n.get_child(0) as Node3D).visible = t > 0.02


## Bands on the street; the tunnel (first child) gets its mesh once it can be seen.
func _piece(i: int) -> Node3D:
	var root := Node3D.new()
	var colors := MetroLooks.tunnel_colors(_color)
	var tunnel := MeshInstance3D.new()
	tunnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tunnel.visible = soft() > 0.02
	root.add_child(tunnel)
	for half: float in [RIBBON_HALF, RIBBON_HALF + RIM]:
		var band := MeshInstance3D.new()
		band.mesh = MetroLooks.mesh(native.call(&"ribbon", i, half, RIBBON_Y, colors))
		band.material_override = _band if half == RIBBON_HALF else _rim
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(band)
	add_child(root)
	return root


## Six numbers per station: id, x, z, heading, rail top, length.
func _update_halls(s: PackedFloat64Array, built: bool) -> void:
	var seen: Dictionary[int, bool] = {}
	for i: int in range(0, s.size(), 6):
		var id := int(s[i])
		seen[id] = true
		if _halls.has(id) and float(_halls[id].get_meta(&"len")) != s[i + 5]:
			_halls[id].free()
			_halls.erase(id)
		if not _halls.has(id):
			_halls[id] = _hall(id, s[i + 5])
		var n := _halls[id]
		n.position = Vector3(s[i + 1], s[i + 4], s[i + 2])
		n.rotation.y = -s[i + 3] - PI * 0.5
		_look(n, built)
	for id: int in _halls.keys():
		if not seen.has(id):
			_halls[id].queue_free()
			_halls.erase(id)


## A station not built yet or being moved shows how it fits there.
func _look(n: Node3D, built: bool) -> void:
	var at := n.transform
	if built:
		n.set_meta(&"at", at)
	var wish: bool = not n.has_meta(&"at") or n.get_meta(&"at") != at
	(n.get_child(1) as MeshInstance3D).material_override = _wish if wish else _plate


func _hall(id: int, length: float) -> Node3D:
	var root := Node3D.new()
	root.set_meta(&"len", length)
	var body := Node3D.new()
	body.visible = soft() > 0.02
	root.add_child(body)
	var wall: String = wall_of.call(id) if wall_of.is_valid() else "fliesen"
	var color: Color = color_of.call(id) if color_of.is_valid() else _color
	for part: Array in MetroLooks.parts(length, wall, color):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.transform = part[1]
		mi.material_override = _solid
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
	for rim: float in [0.0, RIM * 2.0]:
		var plate := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(HALL_WIDTH + rim, length + rim)
		plate.mesh = plane
		plate.material_override = _plate if rim == 0.0 else _rim
		plate.position.y = MetroLayout.STREET + PLATE_Y
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(plate)
	add_child(root)
	return root
