class_name PetProps
extends RefCounted
## Simple objects of the pet corner: the shelter's notice and a basket with a bowl.

const FRAME_DEPTH := 0.03
const POST_RADIUS := 0.03
const POST_HEIGHT := 0.9
const NOTICE_TEXT := "TIERHEIM\nADOPTIEREN"
const BASKET_RADIUS := 0.38
const BASKET_HEIGHT := 0.14
const BOWL_RADIUS := 0.12
const BOWL_HEIGHT := 0.06
const BOWL_OFFSET := Vector3(0.6, 0.0, 0.0)
const FOOD_GLOW := 0.6


## A notice with glowing writing, readable from +z. On a post standing on the floor, or with
## [param on_wall] a flat board to hang on a wall: its back at z 0, its middle at the origin.
static func notice(size: Vector2, on_wall := false) -> Node3D:
	var root := Node3D.new()
	root.name = "TierheimAushang"
	var board := Node3D.new()
	root.add_child(board)
	if on_wall:
		board.position.z = FRAME_DEPTH * 0.5
	else:
		root.add_child(_disc(POST_RADIUS, POST_HEIGHT, _mat(NeonPalette.METAL_DARK, 0.0)))
		board.position.y = POST_HEIGHT + size.y * 0.5
	var frame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x + 0.08, size.y + 0.08, FRAME_DEPTH)
	box.material = _mat(NeonPalette.ROOF_PROP, 0.0)
	frame.mesh = box
	board.add_child(frame)
	var text := Label3D.new()
	text.text = NOTICE_TEXT
	text.font = UiFonts.title()
	text.font_size = 22
	text.pixel_size = 0.003
	text.modulate = NeonPalette.NEON_YELLOW
	text.position.z = FRAME_DEPTH
	board.add_child(text)
	return root


## Basket with a cushion and a bowl beside it, on the floor.
static func basket() -> Node3D:
	var root := Node3D.new()
	root.name = "Koerbchen"
	root.add_child(_disc(BASKET_RADIUS, BASKET_HEIGHT, _mat(NeonPalette.DOG_FUR[3], 0.0)))
	var cushion := _disc(
		BASKET_RADIUS * 0.8, BASKET_HEIGHT * 0.6, _mat(NeonPalette.SCHEME_PINK_LIGHT, 0.0)
	)
	cushion.position.y = 0.03
	root.add_child(cushion)
	var bowl := _disc(BOWL_RADIUS, BOWL_HEIGHT, _mat(NeonPalette.METAL, 0.0))
	bowl.position = BOWL_OFFSET
	root.add_child(bowl)
	var food := _disc(BOWL_RADIUS * 0.75, 0.01, _mat(NeonPalette.WINDOW_WARM, FOOD_GLOW))
	food.position = BOWL_OFFSET + Vector3.UP * BOWL_HEIGHT
	root.add_child(food)
	return root


static func _disc(radius: float, height: float, material: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 12
	c.material = material
	m.mesh = c
	m.position.y = height * 0.5
	return m


static func _mat(color: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m
