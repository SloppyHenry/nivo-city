class_name Flotsam
extends Node3D
## Something a passer-by lost in the water: an umbrella or a hat drifts on the waves, a phone
## sinks to the bed (rules: [code]FlotsamNative[/code], Rust). After a while it is gone and its
## owner has it again.

const NATIVE := &"FlotsamNative"
enum Kind { UMBRELLA, HAT, PHONE }
## Seconds it stays, the last of them fading away under the surface.
const STAYS := 45.0
const FADES := 2.0
## Size in the wave field (figure = 1).
const SIZE := 0.25

var _native: RefCounted
var _age := 0.0
var _last := Vector3.ZERO
## The part of the figure it was; shown again in the end.
var _owner_part: Node3D


## Puts a copy of [param part] into the water below [param parent], leaving with [param vel];
## the part itself is hidden meanwhile.
static func lose(parent: Node, part: Node3D, kind: Kind, vel: Vector3) -> Flotsam:
	if not ClassDB.class_exists(NATIVE) or not part.is_visible_in_tree():
		return null
	var f := Flotsam.new()
	f.set_meta(WaveSources.SIZE_META, SIZE)
	f.top_level = true
	parent.add_child(f)
	var at := part.global_transform
	for mi: MeshInstance3D in _meshes(part):
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.material_override = mi.material_override
		for s: int in mi.get_surface_override_material_count():
			copy.set_surface_override_material(s, mi.get_surface_override_material(s))
		f.add_child(copy)
		copy.transform = (
			Transform3D(Basis.IDENTITY, at.origin).affine_inverse() * mi.global_transform
		)
	f._owner_part = part
	part.visible = false
	f._native = ClassDB.instantiate(NATIVE) as RefCounted
	f._native.call(&"start", kind, at.origin, vel, 0.0)
	f.global_position = at.origin
	f._last = at.origin
	return f


static func _meshes(part: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if part is MeshInstance3D:
		out.append(part)
	for n: Node in part.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


func _physics_process(delta: float) -> void:
	_age += delta
	var water := WaterQuery.native()
	if _age > STAYS or water == null:
		queue_free()
		return
	var at: Vector3 = _native.call(&"step", water, delta)
	var turn: Vector2 = _native.call(&"turn")
	var w := WaterQuery.at(at)
	var shown := at
	if w.wet() and at.y > w.level - 0.4:
		shown.y += WaterQuery.surface_at(at, w.level) - w.level
		var texel := float(WaveField.FULL.y) / float(WaveField.FULL.x)
		shown.y += WaterChop.height(Vector2(at.x, at.z), WaterChop.wind(), texel)
	shown.y -= maxf(_age - (STAYS - FADES), 0.0) * 0.5
	global_transform = Transform3D(Basis.from_euler(Vector3(turn.x, turn.y, 0.0)), shown)
	WaterQuery.bodies.report(self, at, (at - _last) / delta, w.immersion(at.y), w.level)
	_last = at


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_owner_part):
		_owner_part.visible = true
