class_name BuskerGuitar
extends Node3D
## The guitar a busker plays ([constant CitizenReact.PLAY]): a few simple parts in front of
## the body, an open case for coins on the ground and quiet music around them.

const HEAR_M := 28.0
const VOLUME_DB := -8.0
## Position of the body in front of the figure, and how the neck points up.
const AT := Vector3(0.0, 0.92, 0.24)
const TILT := 0.45
const WOOD := NeonPalette.NEON_ORANGE
const DARK := NeonPalette.NIGHT_SKY

var _music: AudioStreamPlayer3D


func _init() -> void:
	name = "Guitar"
	var guitar := Node3D.new()
	guitar.position = AT
	guitar.rotation.z = TILT
	add_child(guitar)
	_part(guitar, Vector3(0.34, 0.27, 0.09), Vector3(-0.12, 0.0, 0.0), WOOD.darkened(0.35))
	_part(guitar, Vector3(0.2, 0.21, 0.09), Vector3(0.1, 0.0, 0.0), WOOD.darkened(0.35))
	_part(guitar, Vector3(0.09, 0.09, 0.02), Vector3(0.0, 0.0, 0.045), DARK)
	_part(guitar, Vector3(0.46, 0.05, 0.04), Vector3(0.42, 0.0, 0.03), WOOD.darkened(0.7))
	_part(guitar, Vector3(0.11, 0.08, 0.04), Vector3(0.69, 0.0, 0.03), DARK)
	_part(self, Vector3(0.95, 0.08, 0.36), Vector3(0.0, 0.04, 0.85), DARK)
	_part(
		self,
		Vector3(0.87, 0.02, 0.28),
		Vector3(0.0, 0.09, 0.85),
		NeonPalette.NEON_PINK.darkened(0.6)
	)


func _part(to: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	box.material = paint
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = at
	VisibilityFade.apply(mesh, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	to.add_child(mesh)


## The guitar of [param body] (made on first use), playing while [param on].
static func show_on(body: Node3D, guitar: BuskerGuitar, on: bool) -> BuskerGuitar:
	if guitar == null and on:
		guitar = BuskerGuitar.new()
		body.add_child(guitar)
	if guitar != null:
		guitar.play(on)
	return guitar


## Shows the guitar and plays while [param on].
func play(on: bool) -> void:
	if visible == on and (_music != null) == on:
		return
	visible = on
	if on and _music == null:
		_music = AudioStreamPlayer3D.new()
		_music.stream = load(SoundPaths.MUSIC) as AudioStream
		_music.volume_db = VOLUME_DB
		_music.max_distance = HEAR_M
		_music.bus = &"SFX"
		_music.autoplay = true
		add_child(_music)
	elif not on and _music != null:
		_music.queue_free()
		_music = null
