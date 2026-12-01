class_name GaitClips
extends RefCounted
## Nacharbeit an den Gang-Clips beim Laden: Knie-Takt (Wunsch B96), ruhigerer Oberkörper und
## beim Gehen ein leicht roboterhafter Ablauf.

## Verzögerung der Knie (Anteil einer Periode) und Zahl der neuen Schlüssel.
const KNEE_DELAY := 0.625
const KNEE_KEYS := 24
## So viel vom Wiegen und Verdrehen des Rumpfs bleibt beim Gehen (1 = wie im Clip).
const WALK_SWAY := 0.3
const SWAY_BONES: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head"]
## Schlüssel je Periode beim Gehen: wenige Stützstellen, dazwischen gleichmäßige Drehung.
const ROBOT_KEYS := 8


static func apply(clip: String, a: Animation) -> void:
	if clip != AvatarMotion.WALK and clip != AvatarMotion.RUN:
		return
	for bone: String in ["LeftLowerLeg", "RightLowerLeg"]:
		_resample(a, _track(a, bone), KNEE_KEYS, KNEE_DELAY)
	if clip == AvatarMotion.RUN:
		return
	for bone: String in SWAY_BONES:
		_calm(a, _track(a, bone), WALK_SWAY)
	for track: int in a.get_track_count():
		_resample(a, track, ROBOT_KEYS, 0.0)


static func _track(a: Animation, bone: String) -> int:
	return a.find_track(NodePath("Skeleton3D:" + bone), Animation.TYPE_ROTATION_3D)


## Setzt [param keys] gleich verteilte Schlüssel, um [param delay] Perioden verschoben.
static func _resample(a: Animation, track: int, keys: int, delay: float) -> void:
	if track < 0:
		return
	var values: Array[Quaternion] = []
	for i: int in keys + 1:
		var at := fposmod(float(i) / keys - delay, 1.0) * a.length
		values.append(a.rotation_track_interpolate(track, at))
	for k: int in range(a.track_get_key_count(track) - 1, -1, -1):
		a.track_remove_key(track, k)
	for i: int in keys + 1:
		a.rotation_track_insert_key(track, a.length * i / keys, values[i])


## Zieht jeden Schlüssel zur mittleren Haltung; die Vorlage der Figur bleibt erhalten.
static func _calm(a: Animation, track: int, keep: float) -> void:
	if track < 0:
		return
	var count := a.track_get_key_count(track)
	var first: Quaternion = a.track_get_key_value(track, 0)
	var sum := Vector4.ZERO
	for k: int in count:
		var q: Quaternion = a.track_get_key_value(track, k)
		var side := 1.0 if q.dot(first) >= 0.0 else -1.0
		sum += Vector4(q.x, q.y, q.z, q.w) * side
	sum = sum.normalized()
	var mean := Quaternion(sum.x, sum.y, sum.z, sum.w)
	for k: int in count:
		var q: Quaternion = a.track_get_key_value(track, k)
		a.track_set_key_value(track, k, mean.slerp(q, keep))
