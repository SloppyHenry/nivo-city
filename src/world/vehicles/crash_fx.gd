class_name CrashFx
extends Node3D
## Display of crashes: a burst of splinters where cars hit and smoke over cars that are
## badly damaged. Decides nothing; the simulation says how wrecked a car is.

## From this damage a car smokes.
const SMOKE_FROM := 0.55
## Most cars smoking at once.
const MAX_SMOKING := 12
const SPLINTERS := 48
const SMOKE_AT := Vector3(0.0, 1.1, 1.3)

var traffic: VehicleTraffic = null
var drive: DriveController = null
var _smoke: Dictionary = {}


## Splinters and glass at [param at]; [param closing] is the impact speed in m/s.
func burst(at: Vector3, closing: float) -> void:
	for color: Color in [NeonPalette.HEADLIGHT, NeonPalette.TAILLIGHT, NeonPalette.METAL]:
		var p := _emitter(color, 0.09, true)
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = clampi(int(closing * SPLINTERS / 60.0), 4, SPLINTERS / 2)
		p.lifetime = 1.1
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 3.0 + closing * 0.4
		p.gravity = Vector3(0.0, -14.0, 0.0)
		p.position = at
		add_child(p)
		p.emitting = true
		p.finished.connect(p.queue_free)


func _process(_delta: float) -> void:
	if traffic == null:
		return
	var wanted: Dictionary = {}
	for v: Vehicle in traffic.vehicles:
		if v.damage >= SMOKE_FROM and v.visible and wanted.size() < MAX_SMOKING:
			wanted[v] = v.damage
	if drive != null and drive.car != null and drive.impact.player_damage >= SMOKE_FROM:
		wanted[drive.car] = drive.impact.player_damage
	for key: Variant in _smoke.keys():
		if not is_instance_valid(key) or not wanted.has(key):
			(_smoke[key] as Node).queue_free()
			_smoke.erase(key)
	for car: Node3D in wanted:
		if not _smoke.has(car):
			_smoke[car] = _new_smoke()
		var p: CPUParticles3D = _smoke[car]
		p.global_position = car.global_transform * SMOKE_AT
		p.color.a = lerpf(0.25, 0.7, (float(wanted[car]) - SMOKE_FROM) / (1.0 - SMOKE_FROM))


func _new_smoke() -> CPUParticles3D:
	var p := _emitter(NeonPalette.METAL.darkened(0.6), 0.5, false)
	p.amount = 24
	p.lifetime = 2.2
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0.0, 0.6, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	add_child(p)
	return p


static func _emitter(color: Color, size: float, glowing: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glowing else mat.shading_mode
	mesh.material = mat
	p.mesh = mesh
	p.color = color
	p.emitting = not glowing
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
