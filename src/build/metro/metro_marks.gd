class_name MetroMarks
extends Node3D
## Marks on top of the subway being built: handles on the points of the tracks, the places for
## stairs with their letters, names of the stations and the place where a station would fit.

const LETTERS := "ABCD"
const FREE := 0
## Why stairs cannot come up at a place, by the code of `MetroNative.places`.
const REASONS: Array[String] = ["", "auf der Fahrbahn", "in einem Haus", "im Wasser"]
## Numbers per place in `MetroNative.places`, per point and station in its state.
const PLACE := 8
const ROW := 6
## An opening is hit within this distance of its middle (m).
const REACH := 5.0

## 0 = street, 1 = below.
var depth := 0.0
var _handles: Array[MeshInstance3D] = []
var _exits: Array[MeshInstance3D] = []
var _letters: Array[Label3D] = []
var _names: Array[Label3D] = []
var _spot := MeshInstance3D.new()
var _disc := CylinderMesh.new()
var _opening := PlaneMesh.new()


func _init() -> void:
	name = "Marken"
	_disc.top_radius = 1.0
	_disc.bottom_radius = 1.0
	_disc.height = 0.1
	_opening.size = MetroLayout.OPENING
	_spot.visible = false
	_spot.mesh = _disc
	_spot.material_override = MetroLooks.plate(Color(NeonPalette.NEON_GREEN, 0.5), 5)
	add_child(_spot)


## Points of the tracks: track, index, x, z, height, 1 = depth set by hand; [param hot] is the
## one under the pointer, [param base] gives the height of the surface.
func show_points(p: PackedFloat64Array, hot: Vector2i, height: float, base: Callable) -> void:
	var n := p.size() / ROW
	while _handles.size() < n:
		_handles.append(_mark(_disc, 10))
	for i: int in _handles.size():
		var h := _handles[i]
		h.visible = i < n
		if i >= n:
			continue
		var j := i * ROW
		var on_street: float = float(base.call(Vector2(p[j + 2], p[j + 3]))) + 0.3
		h.position = Vector3(p[j + 2], lerpf(on_street, p[j + 4], depth), p[j + 3])
		var is_hot := Vector2i(int(p[j]), int(p[j + 1])) == hot
		var side := clampf(height * 0.011, 1.3, 6.0) * (1.5 if is_hot else 1.0)
		h.scale = h.scale.lerp(Vector3.ONE * side, 0.35)
		var c := NeonPalette.NEON_YELLOW if p[j + 5] > 0.5 else NeonPalette.MOON
		(h.material_override as StandardMaterial3D).albedo_color = c


## Places for stairs of `MetroNative.places`; [param all]: also closed ones and letters.
func show_exits(p: PackedFloat64Array, all: bool, hot: int, color: Color) -> void:
	var n := p.size() / PLACE
	while _exits.size() < n:
		_exits.append(_mark(_opening, 6))
		_letters.append(_label(10.0))
	for i: int in _exits.size():
		var j := i * PLACE
		var on := i < n and (all or p[j + 7] > 0.5)
		_exits[i].visible = on
		_letters[i].visible = on and all
		if not on:
			continue
		_exits[i].position = Vector3(p[j + 2], p[j + 3] + 0.3, p[j + 4])
		_exits[i].rotation.y = p[j + 5]
		var c := exit_color(int(p[j + 6]), p[j + 7] > 0.5, color)
		if i == hot:
			c.a = minf(1.0, c.a + 0.3)
		(_exits[i].material_override as StandardMaterial3D).albedo_color = c
		_letters[i].position = _exits[i].position + Vector3.UP * 2.0
		_letters[i].text = LETTERS[int(p[j + 1])]


## Color of a place: used in the color of the line, free pale, blocked red.
static func exit_color(mouth: int, used: bool, color: Color) -> Color:
	if mouth != FREE:
		return Color(NeonPalette.SIGNAL_RED, 0.85 if used else 0.3)
	return Color(color, 0.85) if used else Color(NeonPalette.MOON, 0.3)


## Index of the place next to [param p] in the list of `MetroNative.places`; -1 if none is near.
static func exit_at(places: PackedFloat64Array, p: Vector2) -> int:
	var best := -1
	var best_d := REACH
	for i: int in places.size() / PLACE:
		var d := Vector2(places[i * PLACE + 2], places[i * PLACE + 4]).distance_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


## Names above the stations [id, x, z, heading, rail top, length].
func show_names(s: PackedFloat64Array, name_of: Callable) -> void:
	var n := s.size() / ROW
	while _names.size() < n:
		_names.append(_label(14.0))
	for i: int in _names.size():
		var text := "" if i >= n else str(name_of.call(int(s[i * ROW])))
		_names[i].visible = not text.is_empty()
		if i < n:
			_names[i].text = text
			var y := s[i * ROW + 4] + MetroLayout.STREET + 6.0
			_names[i].position = Vector3(s[i * ROW + 1], y, s[i * ROW + 2])


## Where the station would fit; null hides it.
func show_spot(p: Variant, height: float) -> void:
	_spot.visible = p != null
	if p != null:
		var at: Vector2 = p
		_spot.position = Vector3(at.x, height + 0.4, at.y)
		_spot.scale = Vector3(7.0, 1.0, 7.0)


func _mark(shape: Mesh, order: int) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = shape
	out.material_override = MetroLooks.plate(NeonPalette.MOON, order)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out


func _label(size: float) -> Label3D:
	var out := Label3D.new()
	out.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	out.no_depth_test = true
	out.fixed_size = true
	out.pixel_size = 0.0016
	out.font_size = roundi(size)
	out.outline_size = 4
	out.outline_modulate = NeonPalette.NIGHT_SKY
	out.modulate = NeonPalette.MOON
	out.render_priority = 12
	out.outline_render_priority = 11
	out.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(out)
	return out
