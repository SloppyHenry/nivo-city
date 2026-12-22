class_name SnowTrailMap
extends SubViewport
## The picture behind [SnowTrails]: never cleared as a whole, only drawn when something changed.
## Order per picture: wipe squares that came into reach, let new snow settle (red), then add
## ruts. Squares are filled through clipping controls, so nothing reaches into a neighbour that
## is already filled.

## Squares wiped and filled per update (the first fill takes about a second).
const FILLS := 8
const TILE_PX := int(SnowTrails.TILE_M / SnowTrails.METERS_PER_PX)

## Snow to settle with the next picture (0..1).
var veil := 0.0
var _wipe := _Layer.new()
var _settle := _Layer.new()
var _add := _Layer.new()
var _fields: Array[_Field] = []
## Place in the map -> square of the world it holds.
var _held: Dictionary[Vector2i, Vector2i] = {}
var _wiped: Array[Vector2i] = []
var _new := PackedFloat32Array()
var _wipe_all := true
var _used := 0


class _Layer:
	extends Node2D
	var paint: Callable

	func _draw() -> void:
		paint.call(get_canvas_item())


## One square: the lane ruts [member ruts] go into green, the kept [member tracks] into red.
class _Field:
	extends Control
	var origin := Vector2.ZERO
	var ruts := PackedFloat32Array()
	var tracks := PackedFloat32Array()

	func _draw() -> void:
		SnowRut.draw(get_canvas_item(), ruts, origin, 1)
		SnowRut.draw(get_canvas_item(), tracks, origin, 0)
		ruts = PackedFloat32Array()
		tracks = PackedFloat32Array()


func _init() -> void:
	size = Vector2i(SnowTrails.SIZE, SnowTrails.SIZE)
	disable_3d = true
	gui_disable_input = true
	transparent_bg = false
	render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_wipe.paint = _draw_wipe
	_settle.paint = _draw_settle
	_settle.material = _blend(CanvasItemMaterial.BLEND_MODE_SUB)
	_add.paint = _draw_new
	_add.material = _blend(CanvasItemMaterial.BLEND_MODE_ADD)
	add_child(_wipe)
	add_child(_settle)
	for i: int in FILLS:
		var f := _Field.new()
		f.material = _add.material
		f.clip_contents = true
		f.size = Vector2(TILE_PX, TILE_PX)
		_fields.append(f)
		add_child(f)
	add_child(_add)


static func _blend(mode: CanvasItemMaterial.BlendMode) -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = mode
	return mat


## Square of the world at [param at] (m).
static func tile_of(at: Vector2) -> Vector2i:
	return Vector2i((at / SnowTrails.TILE_M).floor())


## Place of [param tile] in the map, which repeats.
static func slot_of(tile: Vector2i) -> Vector2i:
	return Vector2i(posmod(tile.x, SnowTrails.TILES), posmod(tile.y, SnowTrails.TILES))


func is_blank() -> bool:
	return _held.is_empty()


## Empties the map; every square is filled again.
func forget() -> void:
	_held.clear()
	_new.clear()
	_wipe_all = true


## Squares around [param at] (m) that have to be filled, nearest first, at most [constant FILLS].
func follow(at: Vector2) -> Array[Vector2i]:
	var middle := Vector2i((at / SnowTrails.TILE_M).round())
	var half := SnowTrails.TILES / 2
	var out: Array[Vector2i] = []
	for x: int in range(-half, half):
		for y: int in range(-half, half):
			var tile := middle + Vector2i(x, y)
			if _held.get(slot_of(tile), Vector2i.MAX) != tile:
				out.append(tile)
	if out.size() > FILLS:
		var centre := at / SnowTrails.TILE_M - Vector2(0.5, 0.5)
		out.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool:
				return (
					Vector2(a).distance_squared_to(centre) < Vector2(b).distance_squared_to(centre)
				)
		)
		out.resize(FILLS)
	return out


## Wipes [param tile] and draws the lane ruts [param ruts] and kept [param tracks] there.
func fill(tile: Vector2i, ruts: PackedFloat32Array, tracks: PackedFloat32Array) -> void:
	var slot := slot_of(tile)
	_held[slot] = tile
	_wiped.append(slot)
	var f := _fields[_used]
	_used += 1
	f.position = Vector2(slot * TILE_PX)
	f.origin = Vector2(tile) * SnowTrails.TILE_M
	f.ruts = ruts
	f.tracks = tracks


## Adds a fresh piece ([method SnowRut.make]).
func add(piece: PackedFloat32Array) -> void:
	_new.append_array(piece)


## Draws what has come together; without changes no picture is made.
func flush() -> void:
	if _new.is_empty() and _wiped.is_empty() and veil <= 0.0 and not _wipe_all:
		return
	for item: CanvasItem in [_wipe, _settle, _add]:
		item.queue_redraw()
	for f: _Field in _fields:
		f.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_used = 0


func _draw_wipe(item: RID) -> void:
	if _wipe_all:
		var all := Rect2(0.0, 0.0, SnowTrails.SIZE, SnowTrails.SIZE)
		RenderingServer.canvas_item_add_rect(item, all, Color.BLACK)
	for slot: Vector2i in _wiped:
		var r := Rect2(Vector2(slot * TILE_PX), Vector2(TILE_PX, TILE_PX))
		RenderingServer.canvas_item_add_rect(item, r, Color.BLACK)
	_wipe_all = false
	_wiped.clear()


func _draw_settle(item: RID) -> void:
	if veil > 0.0:
		var all := Rect2(0.0, 0.0, SnowTrails.SIZE, SnowTrails.SIZE)
		RenderingServer.canvas_item_add_rect(item, all, Color(minf(veil, 1.0), 0.0, 0.0))
	veil = 0.0


## The fresh pieces, sorted by the copy of the map they lie in; pieces on the edge of the map
## are drawn on both sides.
func _draw_new(item: RID) -> void:
	var edge := SnowTrails.SIZE * SnowTrails.METERS_PER_PX
	var copies: Dictionary[Vector2i, PackedFloat32Array] = {}
	for i: int in range(0, _new.size(), SnowRut.FLOATS):
		var at := SnowRut.middle(_new, i)
		var r := SnowRut.radius(_new, i)
		var low := Vector2i(((at - Vector2(r, r)) / edge).floor())
		var high := Vector2i(((at + Vector2(r, r)) / edge).floor())
		var piece := _new.slice(i, i + SnowRut.FLOATS)
		for x: int in range(low.x, high.x + 1):
			for y: int in range(low.y, high.y + 1):
				var list: PackedFloat32Array = copies.get(Vector2i(x, y), PackedFloat32Array())
				list.append_array(piece)
				copies[Vector2i(x, y)] = list
	for copy: Vector2i in copies:
		SnowRut.draw(item, copies[copy], Vector2(copy) * edge, 0)
	_new.clear()
