class_name RideGround
extends Node3D
## What one walks on at a ride: stairs, platform, booth and plaza as they are in the model, and
## where that ground counts instead of the street ([InteriorGame] asks [method has]).

## Ground around the model that still belongs to it (m).
const RIM := 0.6
const LOW := -1.5
const HIGH := 14.0
## The body is there while the figure is this close (m).
const NEAR := 90.0
const PLATE := 0.5

static var _all: Array[RideGround] = []
static var _shapes: Dictionary[String, Shape3D] = {}

## `func(world: Vector3) -> bool` for places above the ground (the cabins).
var also := Callable()
var _key := ""
var _outline := PackedVector2Array()
var _plate := Rect2()
var _body: StaticBody3D = null


static func of(key: String, model: Node3D) -> RideGround:
	var out := RideGround.new()
	out.name = "Boden"
	out._key = key
	for p: Vector2 in GlbMeta.footprint(model):
		out._outline.append(Vector2(p.x, -p.y))
	var rect := BuildingAssets.rect(key)
	if out._outline.is_empty():
		out._plate = rect.grow(RIM * 2.0)
		out._outline = _corners(rect.grow(RIM))
	else:
		out._outline = Geometry2D.offset_polygon(out._outline, RIM)[0]
	return out


static func _corners(r: Rect2) -> PackedVector2Array:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


## Is [param at] on the ground of any ride?
static func has(at: Vector3) -> bool:
	return _all.any(func(g: RideGround) -> bool: return g._holds(at))


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _holds(at: Vector3) -> bool:
	if _body == null:
		return false
	var p := to_local(at)
	if p.y > LOW and p.y < HIGH and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), _outline):
		return true
	return also.is_valid() and bool(also.call(at))


## The figure is at [param at]: the ground is there or not.
func follow(at: Vector3) -> void:
	var p := to_local(at)
	var near := Vector2(p.x, p.z).length() < NEAR
	if near == (_body != null):
		return
	if not near:
		_body.queue_free()
		_body = null
		return
	_body = StaticBody3D.new()
	_add(_shape(_key), Vector3.ZERO)
	if _plate.has_area():
		var box := BoxShape3D.new()
		box.size = Vector3(_plate.size.x, PLATE, _plate.size.y)
		var mid := _plate.get_center()
		_add(box, Vector3(mid.x, -PLATE * 0.5, mid.y))
	add_child(_body)


func _add(shape: Shape3D, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	_body.add_child(cs)


## The standing parts of the model with free doorways.
static func _shape(key: String) -> Shape3D:
	if not _shapes.has(key):
		var root := RideModel.open(key)
		RideModel.strip(key, root)
		var skip := BuildingAssets.SKIP + PackedStringArray([RideModel.BOOTHS])
		var solid := GlbFlattener.surfaces_of(root, skip, {})
		var doors := []
		for d: Dictionary in GlbMeta.json_extra(root, &"eingaenge_json"):
			var at := Vector3(float(d["x"]), float(d["z"]), -float(d["y"]))
			doors.append({"pos": at, "richtung": GlbMeta.to_godot(d["richtung"])})
		root.free()
		_shapes[key] = InteriorCollision.shape(InteriorCollision.faces_of([solid], doors, 0.0))
	return _shapes[key]
