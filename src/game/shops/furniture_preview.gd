class_name FurniturePreview
extends SubViewportContainer
## Turning 3D preview of one furniture piece in its own little world: the camera frames the
## model's bounds, it starts in a three-quarter front view and slowly turns. Dragging with the mouse
## turns it by hand; the slow turn resumes after a moment.

const TURN_SPEED := 0.45
const DRAG_TURN := 0.012
const RESUME_AFTER := 2.0
const RENDER_SIZE := Vector2i(512, 384)
## Three-quarter view of the front at the start.
const START_YAW := PI * 0.8

var teil := ""
var _vp := SubViewport.new()
var _pivot := Node3D.new()
var _cam := Camera3D.new()
var _idle := 0.0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.size = RENDER_SIZE
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	_vp.add_child(_world_env())
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	sun.light_energy = 1.4
	_vp.add_child(sun)
	var fill := OmniLight3D.new()
	fill.light_color = NeonPalette.NEON_PINK
	fill.light_energy = 0.8
	fill.omni_range = 8.0
	fill.position = Vector3(-2.0, 1.5, 2.0)
	_vp.add_child(fill)
	_vp.add_child(_pivot)
	_cam.fov = 35.0
	_vp.add_child(_cam)
	_cam.make_current()
	if not teil.is_empty():
		show_piece(teil)


## Shows [param id] (catalog id); an unknown id leaves the stage empty.
func show_piece(id: String, farbe: String = "standard") -> void:
	teil = id
	if not is_inside_tree():
		return
	for c: Node in _pivot.get_children():
		c.queue_free()
	_pivot.rotation = Vector3(0.0, START_YAW, 0.0)
	var node := HomeFurnishing.instantiate_piece(id, farbe)
	if node == null:
		return
	_pivot.add_child(node)
	_frame(_bounds(node))


func _world_env() -> WorldEnvironment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.MOON
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	return we


func _frame(box: AABB) -> void:
	var radius := maxf(box.size.length() * 0.5, 0.2)
	var center := box.get_center()
	var dist := radius / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	var dir := Vector3(0.0, 0.45, 1.0).normalized()
	_cam.position = center + dir * dist
	_cam.look_at(center, Vector3.UP)


static func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n: Node in root.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		var local := root.global_transform.affine_inverse() * vi.global_transform
		var b := local * vi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box if not first else AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)


func _process(delta: float) -> void:
	_idle += delta
	if _idle > RESUME_AFTER:
		_pivot.rotate_y(TURN_SPEED * delta)


func _gui_input(event: InputEvent) -> void:
	var m := event as InputEventMouseMotion
	if m != null and (m.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_pivot.rotate_y(m.relative.x * DRAG_TURN)
		_idle = 0.0
		accept_event()
