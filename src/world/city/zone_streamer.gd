class_name ZoneStreamer
extends Node3D
## Streaming: Chunks nahe der Kamera sind sichtbar, ferne nicht.
##
## Die Entscheidung ist eine statische Hilfsfunktion und damit rein testbar.

const UPDATE_INTERVAL := 0.25
const STREAM_RADIUS := 320.0

var chunks: Array[ZoneChunk] = []
## Abstand der Chunk-Mittelpunkte zur Kamera, ab dem sie ausgeblendet werden.
var radius: float = STREAM_RADIUS
var _timer := 0.0
## Mikrosekunden des letzten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_last: int = 0
## Mikrosekunden des längsten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_max: int = 0


## Nimmt die Chunks entgegen und blendet beim ersten Durchlauf.
func setup(chunk_list: Array[ZoneChunk], stream_radius: float = STREAM_RADIUS) -> void:
	chunks = chunk_list
	radius = stream_radius
	_refresh()


## Blendet alle Chunks entsprechend der Kameraposition.
func _process(delta: float) -> void:
	_timer += delta
	if _timer < UPDATE_INTERVAL:
		return
	_timer = 0.0
	var t0 := Time.get_ticks_usec()
	_refresh()
	_record_build(Time.get_ticks_usec() - t0)


## Merkt [usec] als letzten und ggf. längsten Bau-Schritt.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)


## Kamera holen und jede Sichtbarkeit neu setzen.
func _refresh() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var camera_xz := Vector2(camera.global_position.x, camera.global_position.z)
	for chunk: ZoneChunk in chunks:
		if chunk.always_visible or should_show(chunk.origin, camera_xz, radius):
			chunk.set_active(true)
		else:
			chunk.set_active(false)


## true, wenn ein Chunk-Mittelpunkt innerhalb des Radius' um die Kamera liegt.
static func should_show(origin: Vector2, camera_xz: Vector2, radius: float) -> bool:
	return origin.distance_to(camera_xz) <= radius
