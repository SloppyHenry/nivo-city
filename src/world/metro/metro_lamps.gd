class_name MetroLamps
extends Node3D
## Real light in the two cars nearest to the eye; all others only glow.

const CARS := 2
const PLACES: Array[float] = [-3.2, 1.2, 5.4]
const HEIGHT := 2.75
const REACH := 4.0
## Fades out between these distances from the middle of a car (m).
const FADE_FROM := 14.0
const FADE_TO := 24.0
const WARM := Color("ffd49a")
const AMBER := Color("ffb866")
## Light under the pictures of the LED ceiling.
const MOODS: Array[Color] = [Color("9fc4cc"), Color("f0c08a"), Color("9fd8cc"), Color("e8c0a0")]

var _lamps: Array[OmniLight3D] = []


func _init() -> void:
	name = "Wagenlicht"
	for i: int in CARS * PLACES.size():
		var lamp := OmniLight3D.new()
		lamp.omni_range = REACH
		lamp.light_specular = 0.2
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)


func update(trains: Array[MetroTrain], eye: Vector3) -> void:
	var near: Array[Dictionary] = []
	for t: MetroTrain in trains:
		for n: int in t.cars.size():
			var d := t.cars[n].origin.distance_to(eye)
			if d < FADE_TO:
				near.append({"d": d, "train": t, "car": n})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	for i: int in _lamps.size():
		var lamp := _lamps[i]
		var k := i / PLACES.size()
		lamp.visible = k < near.size()
		if not lamp.visible:
			continue
		var t: MetroTrain = near[k]["train"]
		var at := Vector3(0.0, HEIGHT, PLACES[i % PLACES.size()])
		lamp.position = t.cars[near[k]["car"]] * at
		var fade := 1.0 - smoothstep(FADE_FROM, FADE_TO, float(near[k]["d"]))
		var night := t.line.kind == "nachtlinie"
		lamp.light_energy = (0.26 if night else 0.32) * fade
		var tint := AMBER if night else WARM
		if t.line.kind == "modern":
			tint = MOODS[t.mood_before].lerp(MOODS[t.mood], t.fade)
		lamp.light_color = tint
