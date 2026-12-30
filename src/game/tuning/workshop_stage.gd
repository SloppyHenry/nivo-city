class_name WorkshopStage
extends SubViewport
## The workshop's 3D picture: a small garage in its own world with the car on a turntable.
## The car stands still; the camera glides to the part being changed ([member WorkshopCatalog.View]).
## Rendered at the game's pixel resolution and shown by [WorkshopUi].

## Pixel size of the picture (same grid as the game, see NeonMenuStyle).
const PIXELS := Vector2i(640, 360)
## Camera speed toward a new view (per second, exponential).
const CAM_SPEED := 4.0
const TURNTABLE_RADIUS := 3.3
## Distance of the back and side walls: behind every camera position, also for big cars.
const BACK := 11.5
const SIDE := 14.0
## Joints of the boot lid in the car models; it opens while the boot is being changed.
const LIDS: Array[String] = ["trunk", "tailgate"]
const LID_SPEED := 1.6
## Beats per second a stereo in the open boot shows itself with.
const DEMO_BEATS_S := 1.8
## Length and height (m) that still fit into the standard views.
const FULL_LENGTH := 5.0
const FULL_HEIGHT := 1.75
## Taller cars (m) sit lower in the picture, so the title bar leaves the roof free.
const LOW_ROOF := 1.35
const LIFT := 0.8
## Soft lights around the turntable, so paint and parts are clear from every view:
## position, energy.
const FILL: Array = [
	[Vector3(5.5, 3.6, 5.5), 2.6],
	[Vector3(-5.5, 3.2, 5.0), 1.2],
	[Vector3(6.5, 2.6, -1.0), 1.4],
	[Vector3(-3.0, 3.4, -6.0), 2.2],
]
## Camera position and look-at point per view, car frame (+z = front of the car).
const VIEWS: Dictionary = {
	WorkshopCatalog.View.SCHRAEG: [Vector3(4.8, 2.3, 6.5), Vector3(0.0, 0.75, 0.0)],
	WorkshopCatalog.View.VORN: [Vector3(1.6, 1.7, 7.2), Vector3(0.0, 0.75, 1.2)],
	WorkshopCatalog.View.HINTEN: [Vector3(-2.6, 2.2, -7.2), Vector3(0.0, 0.85, -1.2)],
	WorkshopCatalog.View.SEITE: [Vector3(9.2, 1.5, -0.4), Vector3(0.0, 0.7, -0.4)],
	WorkshopCatalog.View.RAD: [Vector3(4.8, 1.1, 4.4), Vector3(0.6, 0.4, 0.9)],
	WorkshopCatalog.View.DACH: [Vector3(3.2, 4.2, -3.6), Vector3(0.0, 1.0, 0.0)],
	WorkshopCatalog.View.HAUBE: [Vector3(2.6, 3.0, 6.0), Vector3(0.0, 0.7, 1.3)],
	WorkshopCatalog.View.KOFFER: [Vector3(-1.4, 2.7, -6.2), Vector3(0.0, 0.7, -1.4)],
	WorkshopCatalog.View.INNEN: [Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, 2.0)],
}

var car_model: PlayerCarModel
var _car: Node3D
var _cam: Camera3D
var _goal: Array = VIEWS[WorkshopCatalog.View.SCHRAEG]
var _look := Vector3.ZERO
## Boot lid of the shown car, its closed pose and how far it is open (0..1).
var _lid: Node3D
var _lid_rest: Transform3D
var _lid_open := 0.0
var _lid_goal := 0.0
## Longer and taller cars are seen from farther away (1 = a compact coupé).
var _size := 1.0
var _lift := Vector3.ZERO


func _init() -> void:
	size = PIXELS
	own_world_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_build_room()
	_cam = Camera3D.new()
	_cam.fov = 38.0
	add_child(_cam)
	_cam.position = _goal[0]
	_look = _goal[1]
	_cam.look_at_from_position(_cam.position, _look)


## Shows the car of [param plan] with factory paint [param color] and that build.
func show_car(color: Color, plan: Dictionary) -> void:
	if _car != null:
		_car.queue_free()
	_car = Node3D.new()
	_car.name = "Auto"
	_car.position.y = 0.16
	add_child(_car)
	car_model = PlayerCarModel.new()
	car_model.build(_car, color, TuningRules.car_type(plan))
	car_model.show_plan(plan)
	var body := car_model.model
	_size = maxf(1.0, maxf(body.laenge_m / FULL_LENGTH, body.hoehe_m / FULL_HEIGHT))
	_lift = Vector3.UP * maxf(0.0, body.hoehe_m - LOW_ROOF) * LIFT
	_lid = null
	for name: String in LIDS:
		if _lid == null:
			_lid = car_model.scene.find_child(name, true, false) as Node3D
	if _lid != null:
		_lid_rest = _lid.transform
	_lid_open = 0.0


func show_plan(plan: Dictionary) -> void:
	if car_model != null:
		car_model.show_plan(plan)


## Glides the camera to [param view] ([enum WorkshopCatalog.View]).
func focus(view: int) -> void:
	_goal = VIEWS.get(view, VIEWS[WorkshopCatalog.View.SCHRAEG])
	_lid_goal = 1.0 if view == WorkshopCatalog.View.KOFFER else 0.0


func _process(delta: float) -> void:
	var k := 1.0 - exp(-CAM_SPEED * delta)
	var look: Vector3 = _goal[1] + _lift
	var at: Vector3 = look + (_goal[0] - _goal[1]) * _size
	_cam.position = _cam.position.lerp(at, k)
	_look = _look.lerp(look, k)
	_cam.look_at(_look)
	if _lid_open > 0.0 and car_model != null:
		var beat := fmod(Time.get_ticks_msec() / 1000.0 * DEMO_BEATS_S, 1.0)
		car_model.look.pulse(pow(1.0 - beat, 2.0))
	if _lid != null and not is_equal_approx(_lid_open, _lid_goal):
		_lid_open = move_toward(_lid_open, _lid_goal, delta * LID_SPEED)
		_swing_lid(smoothstep(0.0, 1.0, _lid_open))


## Opens the boot lid to [param share] of the angle stored in the model.
func _swing_lid(share: float) -> void:
	var meta := GlbMeta.extras(_lid)
	var stored: Variant = GlbMeta.json_extra(_lid, &"achse_godot")
	var axis := CarParts.vec(stored) if stored is Array else Vector3.RIGHT
	var angle := deg_to_rad(float(meta.get("oeffnen_grad", 70.0))) * share
	_lid.transform = _lid_rest * Transform3D(Basis(axis.normalized(), angle), Vector3.ZERO)


## Floor, walls, roll-up doors, turntable, lights and a neon line: the garage.
func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = NeonPalette.NIGHT_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = NeonPalette.AMBIENT_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	_box(Vector3(30, 0.1, 30), Vector3(0, -0.05, 0), NeonPalette.SIDEWALK, 0.3)
	_box(Vector3(30, 9, 0.4), Vector3(0, 4.5, -BACK), NeonPalette.FOG, 0.9)
	_box(Vector3(0.4, 9, 30), Vector3(-SIDE, 4.5, 0), NeonPalette.FOG, 0.9)
	_box(Vector3(0.4, 9, 30), Vector3(SIDE, 4.5, 0), NeonPalette.FOG, 0.9)
	for i: int in 15:
		_box(
			Vector3(5, 0.22, 0.1),
			Vector3(-5.5, 0.3 + i * 0.3, 0.25 - BACK),
			NeonPalette.AMBIENT,
			0.8
		)
		_box(
			Vector3(5, 0.22, 0.1),
			Vector3(5.5, 0.3 + i * 0.3, 0.25 - BACK),
			NeonPalette.AMBIENT,
			0.8
		)
	_box(Vector3(10, 0.06, 0.06), Vector3(0, 0.05, 0.3 - BACK), NeonPalette.NEON_CYAN, 0.5, 3.0)
	_box(Vector3(3, 0.08, 0.08), Vector3(0, 4.6, 0.3 - BACK), NeonPalette.NEON_PINK, 0.5, 4.0)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TURNTABLE_RADIUS
	cyl.bottom_radius = TURNTABLE_RADIUS + 0.1
	cyl.height = 0.16
	cyl.material = _mat(NeonPalette.SIDEWALK_JOINT, 0.35)
	disc.mesh = cyl
	disc.position.y = 0.08
	add_child(disc)
	var key := SpotLight3D.new()
	key.light_color = NeonPalette.LAMP_WARM
	key.light_energy = 3.5
	key.spot_range = 14.0
	key.spot_angle = 50.0
	key.shadow_enabled = true
	key.position = Vector3(0, 7, 1.5)
	key.rotation_degrees = Vector3(-90, 0, 0)
	add_child(key)
	for side: float in [-1.0, 1.0]:
		var rim := OmniLight3D.new()
		rim.light_color = NeonPalette.NEON_VIOLET if side < 0.0 else NeonPalette.NEON_CYAN
		rim.light_energy = 2.5
		rim.omni_range = 12.0
		rim.position = Vector3(5.0 * side, 3.0, -4.0)
		add_child(rim)
	for spot: Array in FILL:
		var fill := OmniLight3D.new()
		fill.light_color = NeonPalette.CITY_GRADE_HIGH
		fill.light_energy = spot[1]
		fill.light_specular = 0.3
		fill.omni_range = 11.0
		fill.position = spot[0]
		add_child(fill)


func _box(dim: Vector3, at: Vector3, color: Color, rough: float, glow := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dim
	box.material = _mat(color, rough, glow)
	mi.mesh = box
	mi.position = at
	add_child(mi)


static func _mat(color: Color, rough: float, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m
