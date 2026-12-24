class_name HomeGoods
extends RefCounted
## The things that belong to a piece of furniture: dishes in the drawer, food in the fridge,
## shampoo at the tub, a laundry basket beside the machine. They come with the piece and are no
## pieces of the furnishing editor. Which and where: `moebel_zubehoer.json`, written by
## `tools/dev/furniture_parts.py` from the models. What lies behind a door or in a drawer is only
## drawn while it is open.

const DATA := "res://resources/interiors/moebel_zubehoer.json"
const MODEL := "res://assets/models/innen/haushalt/%s.glb"
## Small things are drawn up to this distance (m).
const SEEN_M := 9.0
## Marks things that stand on the floor beside their piece.
const BESIDE := "daneben"
## Floor (m) a thing beside a piece needs round its middle.
const BESIDE_ROOM := 0.24
const INSIDE := &"verdeckt_von"

static var _data: Dictionary = {}
static var _scenes: Dictionary = {}


## `{stuecke, aus, uhr}` of catalogue piece [param teil]; empty without any.
static func entry(teil: String) -> Dictionary:
	if _data.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = raw as Dictionary if raw is Dictionary else {"": {}}
	return _data.get(teil, {})


## Puts the things of piece [param node] in their places. [param free] answers whether a spot
## (piece space) on the floor beside it is clear.
static func put(node: Node3D, teil: String, free: Callable) -> void:
	for row: Array in entry(teil).get("stuecke", []):
		var by := str(row[5])
		var at := Vector3(float(row[1]), float(row[2]), float(row[3]))
		if by == BESIDE and not bool(free.call(at)):
			continue
		var carrier := HomeParts.part_of(node, teil, by) if by not in ["", BESIDE] else node
		var thing := make(str(row[0]), str(row[6]))
		if thing == null or carrier == null:
			continue
		var turn := Basis(Vector3.UP, deg_to_rad(float(row[4])))
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(float(row[7])))
		thing.transform = Transform3D(turn * tilt, at - _origin(carrier, node))
		if bool(row[8]):
			thing.set_meta(INSIDE, by)
			thing.visible = false
		carrier.add_child(thing)


## The thing [param id] with the parts [param states] switched (`a+b`, `-a` = off).
static func make(id: String, states := "") -> Node3D:
	if not _scenes.has(id):
		var path := MODEL % id
		_scenes[id] = load(path) if ResourceLoader.exists(path) else null
	var scene := _scenes[id] as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	HomeFurnishing.tidy(node)
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SEEN_M
	switch(node, states)
	return node


## Switches the states of a thing: full or empty, clean or dirty.
static func switch(node: Node3D, states: String) -> void:
	var wanted := states.split("+", false)
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var extras: Dictionary = n.get_meta("extras", {})
		var part := str(extras.get("teil", ""))
		if not bool(extras.get("umschaltbar", false)) or part in ["", "koerper"]:
			continue
		var on := bool(extras.get("standard_an", true)) and not ("-" + part) in wanted
		(n as Node3D).visible = on or part in wanted


## Draws what lies behind an open door or in an open drawer; the rest goes after
## [param delay] seconds, when it is shut.
static func uncover(node: Node3D, teil: String, on: Dictionary, delay: float) -> void:
	if entry(teil).get("stuecke", []).is_empty():
		return
	var any := false
	for c: Dictionary in HomeParts.controls(teil):
		any = any or (str(c["art"]) == HomeParts.OPENS and bool(on.get(c["id"], false)))
	for n: Node in node.find_children("*", "Node3D", true, false):
		if not n.has_meta(INSIDE):
			continue
		var by := str(n.get_meta(INSIDE))
		var open := any if by.is_empty() else _open(by, on, any)
		var thing := n as Node3D
		if open or delay <= 0.0 or not thing.is_inside_tree():
			thing.visible = open
		elif thing.visible:
			_hide_later(node, thing, teil, delay)


## The baskets of a dishwasher only show with its door open.
static func _open(by: String, on: Dictionary, any: bool) -> bool:
	return any if by.begins_with("korb") else bool(on.get(by, false))


static func _hide_later(node: Node3D, thing: Node3D, teil: String, delay: float) -> void:
	var tween := thing.create_tween()
	tween.tween_interval(delay)
	tween.tween_callback(
		func() -> void:
			var now: Dictionary = node.get_meta(HomeParts.SHOWN, {})
			uncover(node, teil, now, 0.0)
	)


## Place of [param carrier]'s origin in the space of [param node].
static func _origin(carrier: Node3D, node: Node3D) -> Vector3:
	var at := Vector3.ZERO
	var n := carrier
	while n != null and n != node:
		at = n.transform * at
		n = n.get_parent() as Node3D
	return at


## Lets the hands of the clocks go round.
static func wind(node: Node3D, teil: String) -> void:
	for hand: Array in entry(teil).get("uhr", []):
		var part := HomeParts.part_of(node, teil, str(hand[0]))
		if part != null:
			var axis := Vector3(float(hand[1][0]), float(hand[1][1]), float(hand[1][2]))
			HomeParts.turn(part, axis, float(hand[2]) * 10.0, true)
