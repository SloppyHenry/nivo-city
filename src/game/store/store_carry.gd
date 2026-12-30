class_name StoreCarry
extends Node3D
## What a customer carries through the shop, for the own figure and for others: basket at the
## hand, cart in front, goods in it or loose in the hands, the bag after paying.

const BASKET := "korb"
const CART := "wagen"
const BAG := "tuete"
## The bag disappears after so many seconds.
const BAG_S := 25.0
const CART_AHEAD := 0.78
## Most pieces shown; the rest stays invisible below them.
const MAX_SHOWN := 24

static var _shells: Dictionary[String, Mesh] = {}

## The figure that carries.
var body: Avatar
var kind := ""
var _shell := MeshInstance3D.new()
var _goods := Node3D.new()
var _shown := []
var _bag_for := 0.0


func _init() -> void:
	top_level = true
	add_child(_shell)
	add_child(_goods)


## Shows basket [param p_kind] with [param pieces] ([[mesh, longest side]]).
func show_load(p_kind: String, pieces: Array) -> void:
	if p_kind == kind and pieces == _shown:
		return
	_bag_for = 0.0
	kind = p_kind
	_shown = pieces.duplicate()
	_shell.mesh = _shell_of(kind)
	for n: Node in _goods.get_children():
		n.queue_free()
	for i: int in mini(pieces.size(), MAX_SHOWN):
		var piece := MeshInstance3D.new()
		piece.mesh = pieces[i][0]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var room := 0.4 if kind.is_empty() else 0.17
		var scale_to := minf(1.0, room / maxf(float(pieces[i][1]), 0.01))
		piece.transform = Transform3D(Basis.from_scale(Vector3.ONE * scale_to), _slot(i))
		_goods.add_child(piece)


## The shopping bag after paying.
func show_bag() -> void:
	show_load(BAG, [])
	_bag_for = BAG_S


func is_empty() -> bool:
	return kind.is_empty() and _shown.is_empty()


func _process(delta: float) -> void:
	if _bag_for > 0.0:
		_bag_for -= delta
		if _bag_for <= 0.0:
			show_load("", [])
	visible = is_instance_valid(body) and body.is_visible_in_tree() and not is_empty()
	if not visible:
		return
	var turn := Basis(Vector3.UP, body.global_rotation.y)
	if kind == CART:
		global_transform = Transform3D(turn, body.global_position + turn.z * CART_AHEAD)
	elif kind.is_empty():
		var at := (body.bone_position("LeftHand") + body.bone_position("RightHand")) * 0.5
		global_transform = Transform3D(turn, at + turn.z * 0.16)
	else:
		global_transform = Transform3D(turn, body.bone_position("LeftHand"))


## Place of piece [param i] in the basket, the cart or the arms.
func _slot(i: int) -> Vector3:
	match kind:
		CART:
			@warning_ignore("integer_division")
			var layer := i / 8
			@warning_ignore("integer_division")
			var row := (i % 8) / 2
			return Vector3((i % 2) * 0.18 - 0.09, 0.56 + layer * 0.12, row * 0.17 - 0.25)
		BASKET:
			@warning_ignore("integer_division")
			var layer := i / 6
			@warning_ignore("integer_division")
			var row := (i % 6) / 3
			return Vector3((i % 3) * 0.13 - 0.13, -0.33 + layer * 0.1, row * 0.13 - 0.065)
	return Vector3((i % 3) * 0.12 - 0.12, floorf(i / 3.0) * 0.12, 0.0)


static func _shell_of(p_kind: String) -> Mesh:
	if p_kind.is_empty():
		return null
	if not _shells.has(p_kind):
		var m := StoreMesh.new()
		match p_kind:
			CART:
				add_cart(m)
			BAG:
				m.taper(Vector3(0, -0.24, 0), Vector3(0.24, 0.3, 0.14), 1.1, NeonPalette.SAND)
				m.box(Vector3(0, -0.04, 0), Vector3(0.12, 0.1, 0.01), NeonPalette.TREE_TRUNK)
				var stripe := Vector3(0.262, 0.05, 0.152)
				m.box(Vector3(0, -0.2, 0), stripe, NeonPalette.NEON_PINK.darkened(0.2))
			_:
				add_basket(m, Vector3(0, -0.36, 0), true)
		_shells[p_kind] = m.build()
	return _shells[p_kind]


## A shopping basket whose floor is at [param at]; [param up]: with raised handle.
static func add_basket(m: StoreMesh, at: Vector3, up: bool) -> void:
	var c := NeonPalette.NEON_ORANGE.darkened(0.25)
	m.box(at, Vector3(0.4, 0.015, 0.27), c.darkened(0.3))
	for z: float in [-0.135, 0.135]:
		m.box(at + Vector3(0, 0.1, z), Vector3(0.42, 0.2, 0.012), c)
	for x: float in [-0.205, 0.205]:
		m.box(at + Vector3(x, 0.1, 0), Vector3(0.012, 0.2, 0.27), c)
	if up:
		for x: float in [-0.2, 0.2]:
			m.box(at + Vector3(x, 0.28, 0), Vector3(0.014, 0.17, 0.014), NeonPalette.METAL)
		m.box(at + Vector3(0, 0.36, 0), Vector3(0.41, 0.018, 0.018), NeonPalette.METAL)


## A cart on its wheels, pushed towards +Z.
static func add_cart(m: StoreMesh) -> void:
	var c := NeonPalette.METAL.lightened(0.25)
	m.box(Vector3(0, 0.52, 0), Vector3(0.44, 0.015, 0.74), c.darkened(0.4))
	for h: float in [0.6, 0.7, 0.8, 0.9]:
		for x: float in [-0.23, 0.23]:
			m.box(Vector3(x, h, 0), Vector3(0.012, 0.012, 0.78), c)
		for z: float in [-0.38, 0.38]:
			m.box(Vector3(0, h, z), Vector3(0.46, 0.012, 0.012), c)
	for x: float in [-0.23, 0.23]:
		for z: float in [-0.38, -0.12, 0.12, 0.38]:
			m.box(Vector3(x, 0.71, z), Vector3(0.012, 0.4, 0.012), c)
		m.box(Vector3(x * 0.9, 0.3, -0.05), Vector3(0.02, 0.44, 0.02), c)
		m.box(Vector3(x * 0.9, 0.1, 0), Vector3(0.02, 0.02, 0.7), c)
		for z: float in [-0.3, 0.3]:
			m.box(Vector3(x * 0.9, 0.05, z), Vector3(0.03, 0.09, 0.09), NeonPalette.ASPHALT)
	var grip := Vector3(0.46, 0.035, 0.035)
	m.box(Vector3(0, 0.96, -0.44), grip, NeonPalette.NEON_ORANGE.darkened(0.25))
