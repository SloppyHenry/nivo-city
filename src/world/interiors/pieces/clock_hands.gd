class_name ClockHands
extends Node3D
## The hands of a wall clock of the furniture, showing the game time. The model carries none;
## its face looks to -z with the origin at the middle of its lower edge.

## Middle of the face per clock model (m); other pieces get no hands.
const FACES := {
	"wanduhr_rund": Vector3(0.0, 0.231, -0.035),
	"wanduhr_neon": Vector3(0.0, 0.2375, -0.002),
	# The platform clock places its hands itself ([MetroFurniture]).
	"bahnsteiguhr": Vector3.ZERO,
}
## Length, width and how far above the face, per hand: hour, minute.
const HANDS: Array[Vector3] = [Vector3(0.095, 0.020, 0.0), Vector3(0.145, 0.012, -0.002)]
const THICK := 0.002
## Shown where no game runs (shop and editor pictures).
const RESTING := 10.0 + 10.0 / 60.0
## Hands are drawn as long as the clock can be read (m).
const FAR := 14.0

## Game hours now (0..24), set by the running game ([WeatherLink]).
static var hours := Callable()
static var _meshes: Array[BoxMesh] = []

var _hands: Array[Node3D] = []


## The hands of clock [param part] at the origin of the piece, null for any other piece.
static func of(part: String) -> ClockHands:
	if not FACES.has(part):
		return null
	var node := ClockHands.new()
	node.name = "Zeiger"
	node._build(FACES[part])
	return node


## Hands for every transform in [param xfs] of the piece [param part], below [param parent].
static func hang(part: String, xfs: Array[Transform3D], parent: Node3D) -> void:
	for xf: Transform3D in xfs if FACES.has(part) else []:
		var node := of(part)
		node.transform = xf
		parent.add_child(node)


## Turn of hour and minute hand at [param at] game hours, clockwise from twelve (radians).
static func angles(at: float) -> Vector2:
	return Vector2(fposmod(at, 12.0) / 12.0, fposmod(at, 1.0)) * TAU


func _build(face: Vector3) -> void:
	if _meshes.is_empty():
		var dark := StandardMaterial3D.new()
		dark.albedo_color = NeonPalette.ROOF
		for hand: Vector3 in HANDS:
			var mesh := BoxMesh.new()
			mesh.size = Vector3(hand.y, hand.x, THICK)
			mesh.material = dark
			_meshes.append(mesh)
	for i: int in HANDS.size():
		var pivot := Node3D.new()
		pivot.position = face + Vector3(0.0, 0.0, HANDS[i].z)
		var shape := MeshInstance3D.new()
		shape.mesh = _meshes[i]
		# From a short tail behind the middle to the tip.
		shape.position.y = HANDS[i].x * 0.4
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shape.visibility_range_end = FAR
		pivot.add_child(shape)
		add_child(pivot)
		_hands.append(pivot)
	show_time(RESTING)


## The face looks to -z, so a positive turn around z runs clockwise for who reads it.
func show_time(at: float) -> void:
	var turn := angles(at)
	_hands[0].rotation.z = turn.x
	_hands[1].rotation.z = turn.y


func _process(_delta: float) -> void:
	if hours.is_valid():
		show_time(float(hours.call()))
