extends "res://tools/dev/rides/wheel_run.gd"
## Sequence for [code]wheel_probe.gd[/code] at the wheel of the bundled city.

const CITY_PARTS: Array[String] = ["weg", "fahrt", "umgebung", "bilder", "zeit"]
const AT_CITY := Transform3D(Basis.IDENTITY, Vector3(420.0, 0.0, -478.0))
## From the sidewalk over the bridge to the stairs.
const BRIDGE: Array[Vector3] = [
	Vector3(1.6, 0.0, 43.5), Vector3(1.6, 0.0, 34.0), Vector3(1.6, 0.0, 28.0)
]
## Beside bridge and plaza the railing holds: [from, to] in local x and z.
const HELD: Array[Array] = [
	[Vector2(7.0, 41.0), Vector2(7.0, 32.0)],
	[Vector2(-7.0, 41.0), Vector2(-7.0, 32.0)],
	[Vector2(30.9, 23.0), Vector2(30.9, 32.0)],
	[Vector2(-30.9, 23.0), Vector2(-30.9, 32.0)],
	[Vector2(-20.0, 22.0), Vector2(-20.0, 32.0)],
	[Vector2(2.0, 35.0), Vector2(9.0, 35.0)],
]
## Half width and half depth of what the cabins sweep, with room to spare (m).
const SWEPT := Vector2(70.0, 6.0)

var _low := INF
var _wet := 0


func _parts() -> Array[String]:
	return CITY_PARTS


func _site(model: String) -> Transform3D:
	return AT_CITY if _bare else super("mondrad_uferplatz" if model == "mondrad" else model)


func _watch() -> void:
	_low = minf(_low, _here(AT_CITY).y)
	if int(_modes.avatar.swim.posture) != AvatarSwim.Posture.DRY:
		_wet += 1


func _weg() -> void:
	var xf := _site("mondrad")
	print("  Rad steht bei %s, Räder %d" % [xf.origin, Rides.all().size()])
	_check(Rides.all().size() == 1, "ein Rad in der Stadt")
	_stand(xf, Vector3(9.0, 0.3, 43.5))
	await _wait(6.0)
	print("  Gehweg %s" % _here(xf))
	_low = INF
	_wet = 0
	get_tree().physics_frame.connect(_watch)
	for goal: Vector3 in BRIDGE + WAY:
		await _walk_to(xf * goal)
		print("  Ziel %s, jetzt %s" % [goal, _here(xf)])
	_check(absf(_here(xf).y - 5.0) < 0.1, "vom Gehweg auf den Steig, %s" % _here(xf))
	_check(_low > -0.15 and _wet == 0, "nie tiefer als %.2f m, %d-mal nass" % [_low, _wet])
	for way: Array in HELD:
		await _held(xf, way[0], way[1])
	get_tree().physics_frame.disconnect(_watch)


func _held(xf: Transform3D, from: Vector2, to: Vector2) -> void:
	_stand(xf, Vector3(from.x, 0.2, from.y))
	await _wait(1.5)
	print("  steht %s, Boden des Rads %s" % [_here(xf), RideGround.has(_modes.avatar.position)])
	_wet = 0
	await _walk_to(xf * Vector3(to.x, 0.0, to.y))
	var at := _here(xf)
	var through := Vector2(at.x, at.z).distance_to(to) < 1.0
	if through:
		_modes.avatar.camera.make_current()
		await _wait(1.0)
		await _shot("durch_%d_%d" % [from.x, from.y])
		print("  Haltung %d, %s" % [_modes.avatar.swim.posture, _here(xf)])
	_check(_wet == 0 and not through, "Geländer hält bei %s, jetzt %s" % [from, at])


## Houses the cabins would touch, and what stands on the plaza.
func _umgebung() -> void:
	var world := get_tree().current_scene
	var city := world.get_node("PixelViewport/SubViewport/Scene3D/Buildings") as CityBuildings
	var hits := 0
	for p: GlbPlacement in city.placements:
		var key := p.group + "/" + p.model
		if p.transform.origin.distance_to(AT_CITY.origin) > 220.0 or RideModel.known(key):
			continue
		var box := AT_CITY.affine_inverse() * p.transform * BuildingAssets.aabb(key)
		var gap := Vector2(
			maxf(box.position.x - SWEPT.x, -SWEPT.x - box.end.x),
			maxf(box.position.z - SWEPT.y, -SWEPT.y - box.end.z)
		)
		var free := maxf(gap.x, gap.y)
		if free < 40.0:
			print("  %s: %.0f m neben dem Rad, %.0f m hoch" % [key, free, box.end.y])
		hits += int(free < 0.0)
	_check(hits == 0, "%d Häuser im Schwenkbereich" % hits)


func _bare_parts() -> Array[String]:
	return ["zeit", "bilder"]


func _bilder() -> void:
	var xf := AT_CITY
	_stand(xf, Vector3(0.0, 0.1, 43.0))
	await _wait(8.0)
	_check(WorldGround.harbours != null, "Kanal ist da")
	var views := {
		"stadt_uferstrasse": [Vector3(-45, 2.4, 47), Vector3(5, 22, 0)],
		"stadt_steg": [Vector3(-14, 4.5, 50), Vector3(2, 6, 20)],
		"stadt_wasser": [Vector3(-26, 2.0, 40), Vector3(4, -0.2, 31)],
		"stadt_broadway": [Vector3(-195, 3.0, 45), Vector3(0, 55, 0)],
		"stadt_vela": [Vector3(-90, 25, -190), Vector3(0, 50, 0)],
		"stadt_oben": [Vector3(110, 90, 190), Vector3(0, 45, 0)],
		"stadt_kanal": [Vector3(-75, 3.0, 41), Vector3(-55, -0.2, 32)],
		"stadt_kinoseite": [Vector3(75, 3, 45), Vector3(0, 50, 0)],
	}
	for v: String in views:
		_look(xf * (views[v][0] as Vector3), xf * (views[v][1] as Vector3))
		await _wait(5.0)
		await _shot(v)


## In front of the wheel, from a cabin at the top and from the Broadway.
func _zeit() -> void:
	for v: Array in [
		["davor", Vector3(6, 2, 45), Vector3(0, 30, 0)],
		["gondel_oben", Vector3(0, 132, 4), Vector3(-160, 40, 330)],
		["broadway", Vector3(-195, 3, 45), Vector3(0, 55, 0)],
	]:
		_stand(AT_CITY, Vector3((v[1] as Vector3).x, 0.3, 45.0))
		_look(AT_CITY * (v[1] as Vector3), AT_CITY * (v[2] as Vector3))
		await _wait(8.0)
		var from := Time.get_ticks_usec()
		for i: int in COUNTED:
			await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - from) / 1000.0 / COUNTED
		print("ZEIT %s %s %.2f ms" % ["leer" if _bare else "rad", v[0], ms])
