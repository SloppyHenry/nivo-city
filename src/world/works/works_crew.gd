class_name WorksCrew
extends Node3D
## The shift in the control room: people in white with a cap at the desks nobody else needs and
## at the wall. They are only here while somebody is near, and keep their places: these chairs
## are not among the seats of the house.

const SITS := "sitzen-loop"
const STANDS := "warten-loop"
const OUTFITS: Array[String] = ["doctor_m", "doctor_f"]
## Model -> per person clip, place in the model (chairs: middle of the cushion) and turn (°).
const PLACES: Dictionary[String, Array] = {
	"kraftwerk/kw_kontrolle":
	[
		[SITS, Vector3(-6.854, 4.487, -4.845), 8.0],
		[SITS, Vector3(-4.175, 4.487, -4.948), 357.0],
		[SITS, Vector3(-5.3, 4.487, -2.63), 0.0],
		[STANDS, Vector3(-2.607, 4.0, -6.135), 353.0],
	],
}
const NEAR_M := 30.0
## They stay until somebody is so much farther away (m).
const SLACK_M := 6.0
const LOOK_EVERY := 0.5
## Everyone is at another point of the clip (s).
const APART_S := 1.7

var _key := ""
var _next := 0.0


## Puts the shift under [param parent] for every house among [param placed] that has one.
static func hang(parent: Node3D, placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		var key := WorksState.key_of(p)
		if PLACES.has(key):
			var out := WorksCrew.new()
			out._key = key
			out.transform = p.transform
			parent.add_child(out)


func _process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = LOOK_EVERY
		_look()
	var now := Time.get_ticks_msec() / 1000.0
	for i: int in get_child_count():
		(get_child(i) as NightFigure).play(str(PLACES[_key][i][0]), now + i * APART_S)


func _look() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var middle := to_global(PLACES[_key][0][1] as Vector3)
	var far := cam.global_position.distance_to(middle)
	if far < NEAR_M and get_child_count() == 0:
		for i: int in (PLACES[_key] as Array).size():
			_add(i)
	elif far > NEAR_M + SLACK_M:
		for n: Node in get_children():
			remove_child(n)
			n.queue_free()


func _add(index: int) -> void:
	var f := NightFigure.new()
	f.transform = stand(PLACES[_key][index])
	add_child(f)
	f.setup(index, look(index))


## Where the feet of the person at [param place] are; figures look towards +Z.
static func stand(place: Array) -> Transform3D:
	var turn := Basis(Vector3.UP, deg_to_rad(float(place[2])) + PI)
	var at := place[1] as Vector3
	if str(place[0]) == SITS:
		at -= turn * (HouseSeats.HIPS - Vector3(0.0, SitFit.HIP_LIFT, 0.0))
	return Transform3D(turn, at)


## Person [param index] of the shift in its white clothes.
static func look(index: int) -> CitizenProfile:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("schicht %d" % index)
	var out := CitizenProfileGenerator.generate(rng)
	out.outfit = OUTFITS[index % OUTFITS.size()]
	out.hair_style = CitizenProfile.HairStyle.CAP
	out.hair_color = NeonPalette.CITY_MOON
	out.top_color = NeonPalette.CITY_MOON
	out.bottom_color = NeonPalette.CITY_MOON
	out.jacket_color = NeonPalette.CITY_MOON
	out.accessory = CitizenProfile.Accessory.NONE
	return out
