class_name LodSwitch
extends Node
## Schaltet Gebäude-Stapel zwischen Nah und Fern mit Hysterese: bis [constant HYSTERESIS] vor
## der Grenze bleibt "nah", erst so weit dahinter wird "fern"; dazwischen gilt der alte
## Stand. So springt beim Fahren nichts hin und her. Beide Hälften eines Stapels haben
## denselben Mittelpunkt, also ist immer genau eine sichtbar (die Sichtweiten-Ränder von
## Godot ließen im Übergangsband Lücken).

const HYSTERESIS := 15.0
## Neu prüfen, sobald sich die Kamera so weit bewegt hat (m).
const STEP := 3.0
const META_FAR := &"lod_far"

var _nodes: Array[Node3D] = []
var _centers: PackedVector3Array = []
var _limits: PackedFloat32Array = []
var _fresh: Array[int] = []
var _last := Vector3.INF


## Meldet [node] an: [param far] = Fern-Hälfte, Grenze [param limit] um [param center].
func add(node: Node3D, center: Vector3, limit: float, far: bool) -> void:
	node.set_meta(META_FAR, far)
	_fresh.append(_nodes.size())
	_nodes.append(node)
	_centers.append(center)
	_limits.append(limit)


## Hängt [param mesh] als Fern-Hälfte unter [param root] (Inseln) und meldet sie an.
func add_far_mesh(root: Node3D, label: String, mesh: Mesh, center: Vector3, limit: float) -> void:
	var far := MeshInstance3D.new()
	far.name = label
	far.mesh = mesh
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(far)
	add(far, center, limit, true)


## true = Fern-Hälfte zeigen; [param was_far] gilt innerhalb des Hysterese-Bands.
static func wants_far(distance: float, limit: float, was_far: bool) -> bool:
	if distance > limit + HYSTERESIS:
		return true
	if distance < limit - HYSTERESIS:
		return false
	return was_far


## Zeigt überall die Fern- ([param far]) oder die Nah-Hälfte, bis zum nächsten [method update]
## nach Kamerabewegung (Bildvergleich).
func force(far: bool) -> void:
	for node: Node3D in _nodes:
		if is_instance_valid(node):
			node.visible = node.get_meta(META_FAR) == far
	_fresh.clear()
	_last = Vector3.INF


## Mittelpunkt eines Stapels aus seinen Lagen.
static func center_of(xfs: Array[Transform3D]) -> Vector3:
	var sum := Vector3.ZERO
	for x: Transform3D in xfs:
		sum += x.origin
	return sum / maxi(xfs.size(), 1)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		update(cam.global_position)


## Passt alle Stapel an die Kameralage [param eye] an; neue sofort, sonst erst nach [constant STEP].
func update(eye: Vector3) -> void:
	for i: int in _fresh:
		_apply(i, eye, true)
	_fresh.clear()
	if eye.distance_to(_last) < STEP:
		return
	_last = eye
	var dead := false
	for i: int in _nodes.size():
		if is_instance_valid(_nodes[i]):
			_apply(i, eye, false)
		else:
			dead = true
	if dead:
		_compact()


func _apply(i: int, eye: Vector3, initial: bool) -> void:
	if not is_instance_valid(_nodes[i]):
		return
	var node := _nodes[i]
	var far: bool = node.get_meta(META_FAR)
	var d := eye.distance_to(_centers[i])
	var now_far := d > _limits[i]
	if not initial:
		now_far = wants_far(d, _limits[i], node.get_meta(&"lod_is_far", now_far))
	node.set_meta(&"lod_is_far", now_far)
	node.visible = now_far == far


func _compact() -> void:
	var keep := 0
	for i: int in _nodes.size():
		if not is_instance_valid(_nodes[i]):
			continue
		_nodes[keep] = _nodes[i]
		_centers[keep] = _centers[i]
		_limits[keep] = _limits[i]
		keep += 1
	_nodes.resize(keep)
	_centers.resize(keep)
	_limits.resize(keep)
