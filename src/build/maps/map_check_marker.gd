class_name MapCheckMarker
extends Node3D
## Marks the chosen finding of the map check in the 3D view: a light beam with a pulsing
## ring on the ground, red for errors, yellow for hints.

const BEAM_HEIGHT := 60.0
const RING_RADIUS := 6.0
const PULSE_SPEED := 4.0

var _beam := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _mat := StandardMaterial3D.new()
var _t := 0.0


func _ready() -> void:
	name = "PruefMarke"
	visible = false
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	var beam := CylinderMesh.new()
	beam.top_radius = 0.6
	beam.bottom_radius = 0.6
	beam.height = BEAM_HEIGHT
	_beam.mesh = beam
	_beam.position.y = BEAM_HEIGHT * 0.5
	var ring := TorusMesh.new()
	ring.inner_radius = RING_RADIUS - 0.8
	ring.outer_radius = RING_RADIUS
	_ring.mesh = ring
	_ring.position.y = 0.5
	for m: MeshInstance3D in [_beam, _ring]:
		m.material_override = _mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


## Shows the mark at [param where] (xz) on height [param y].
func show_at(where: Vector2, y: float, error: bool) -> void:
	position = Vector3(where.x, y, where.y)
	_mat.albedo_color = Color(NeonPalette.SIGNAL_RED if error else NeonPalette.SIGNAL_YELLOW, 0.8)
	_t = 0.0
	visible = true


func hide_mark() -> void:
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var s := 1.0 + 0.25 * sin(_t * PULSE_SPEED)
	_ring.scale = Vector3(s, 1.0, s)
