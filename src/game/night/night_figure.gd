class_name NightFigure
extends Node3D
## One guest or one of the staff in a pub or club: a citizen's body that plays the clip the
## rules name ([NightVenues]) with the matching part in the hand. Rests while off screen.

const FADE_S := 0.6
const BLEND := 0.2
## Further off (s) than this from the common clock, the clip jumps back to it.
const DRIFT := 0.3
## Changes without blending: the glass would sweep through the body.
const HARD: PackedStringArray = [
	"barhocker_trinken", "barhocker_sitzen-loop", "billard_stossen", "billard_warten-loop"
]

## Gaits of the everyday clips and the speed (m/s) they are made for.
const WALKS := "Walk"
const RUNS := "Run"
const PACES: Dictionary[String, float] = {WALKS: V2CitizenBody.WALK_PACE, RUNS: 3.2}
const RUN_FROM := 2.0

var person := -1
## Clip shown now, as in the model data.
var clip := ""
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _hands := NightHands.new()
var _meshes: Array[MeshInstance3D] = []
var _shown := 0.0
var _leaving := false
var _on_screen: VisibleOnScreenNotifier3D


## Builds the body of [param p_person]; the same number always looks the same, unless
## [param profile] says how.
func setup(p_person: int, profile: CitizenProfile = null) -> void:
	person = p_person
	if profile == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = p_person
		profile = CitizenProfileGenerator.generate(rng)
	profile.accessory = CitizenProfile.Accessory.NONE
	var body := V2CitizenBody.new()
	add_child(body)
	body.setup(profile)
	_player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = body.find_child("Skeleton3D", true, false) as Skeleton3D
	for m: Node in body.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(m as MeshInstance3D)
	_on_screen = VisibleOnScreenNotifier3D.new()
	_on_screen.aabb = AABB(Vector3(-0.8, -0.3, -0.8), Vector3(1.6, 2.4, 1.6))
	add_child(_on_screen)
	_fade(0.0)


## Shows [param p_clip], running for [param since] seconds.
func play(p_clip: String, since: float) -> void:
	if _player == null:
		return
	var in_lib := NightClips.ensure(_player, p_clip)
	if in_lib == &"":
		return
	var length := _player.get_animation(in_lib).length
	var at := fmod(since, length) if p_clip.ends_with("-loop") else minf(since, length)
	if p_clip != clip:
		_player.speed_scale = 1.0
		var hard := clip in HARD and p_clip in HARD
		_player.play(in_lib, 0.0 if hard or clip.is_empty() else BLEND)
		_player.seek(at)
		clip = p_clip
		_hands.show_clip(_skeleton, p_clip)
		return
	var off := absf(_player.current_animation_position - at) if _player.is_playing() else 0.0
	if minf(off, length - off) > DRIFT:
		_player.seek(at)


## Walks (or runs) at [param pace] m/s; whoever calls moves the figure.
func walk(pace: float) -> void:
	if _player == null:
		return
	var gait := RUNS if pace > RUN_FROM else WALKS
	if clip != gait:
		clip = gait
		_player.play(gait, BLEND)
		_hands.show_clip(_skeleton, "")
	_player.speed_scale = pace / float(PACES[gait])


func cast_shadows(on: bool) -> void:
	var cast := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if on
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for m: MeshInstance3D in _meshes:
		m.cast_shadow = cast


## Fades out and disappears.
func leave() -> void:
	_leaving = true


func _process(delta: float) -> void:
	if _shown < 1.0 or _leaving:
		_fade(move_toward(_shown, 0.0 if _leaving else 1.0, delta / FADE_S))
		if _leaving and _shown <= 0.0:
			queue_free()
	if _player == null:
		return
	# The rules' next call puts a figure that was off screen back in time.
	var seen := _on_screen.is_on_screen()
	_player.active = seen
	if seen and _player.is_playing():
		_hands.at(_player.current_animation_position)


func _fade(to: float) -> void:
	_shown = to
	for m: MeshInstance3D in _meshes:
		m.transparency = 1.0 - to
