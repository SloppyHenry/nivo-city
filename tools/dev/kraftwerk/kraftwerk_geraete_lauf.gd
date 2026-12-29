extends "res://tools/dev/kraftwerk/kraftwerk_probe_lauf.gd"
## The sequence with the machines at work and looks into the rooms.

## Looks into the rooms: [name, model, eye, target].
const ROOMS: Array[Array] = [
	["leitwarte", "kontrolle", Vector3(3.2, 6.6, -1.6), Vector3(-10, 4.6, -5.5)],
	["leitwarte_tafel", "kontrolle", Vector3(-2.6, 5.9, -4.6), Vector3(-14, 5.6, -4.7)],
	["halle_quer", "halle", Vector3(28.0, 6.0, 10.5), Vector3(-10, 2.5, -4.0)],
	["halle_lager", "halle", Vector3(18.5, 2.4, -4.6), Vector3(6, 1.5, -11.0)],
	["halle_werkstatt", "halle", Vector3(-6.0, 2.4, -5.0), Vector3(-20, 1.2, -11.0)],
	["reaktor_saal", "reaktor", Vector3(-3.5, 10.2, 3.6), Vector3(4, 9.0, -14.0)],
	["reaktor_becken", "reaktor", Vector3(10.8, 17.0, -6.5), Vector3(-8, 4.0, -6.5)],
	["einlauf", "einlauf", Vector3(-10.0, 2.0, 5.0), Vector3(6, 1.0, 1.0)],
	["turm_innen", "kuehlturm", Vector3(3.0, 2.8, -20.0), Vector3(0, 30, 12)],
]


## At every desk and lever: the key names what it does, pressing it moves the machine.
func _geraete() -> void:
	await _clock(NIGHT)
	var use := get_tree().current_scene.get_node("WorksUse") as WorksUse
	_check(use.machines != null and not use.machines.machines.is_empty(), "Geräte auf der Karte")
	var chosen := Array(OS.get_cmdline_user_args()).filter(HOUSES.has)
	for n: String in HOUSES if chosen.is_empty() else chosen:
		var xf := _site(n)
		var key := "kraftwerk/kw_" + n
		if WorksState.plans(key).is_empty():
			continue
		await _arrive(xf, key)
		for m: WorksMachines.Machine in use.machines.machines:
			if m.key == key and m.place.origin.distance_to(xf.origin) < 1.0:
				await _work(use, xf, m)


func _work(use: WorksUse, xf: Transform3D, m: WorksMachines.Machine) -> void:
	var label := "%s %s" % [m.key.get_file(), m.label()]
	_stand(xf, WorksState.vec(m.plan["at"]) + Vector3.UP * 0.1)
	await _wait(1.2)
	var at := _here(xf)
	var off := at.distance_to(WorksState.vec(m.plan["at"]))
	_check(off < 1.3, "%s: Figur steht am Pult, %.2f m daneben bei %s" % [label, off, at])
	var texts: Array = m.plan["texte"]
	for k: int in texts.size():
		var before := int(m.stand()[1])
		if str(texts[before]).is_empty():
			break
		var verb := use.verb()
		for wait: int in 20:
			if not verb.is_empty():
				break
			await _wait(0.25)
			verb = use.verb()
		_check(verb == str(texts[before]), "%s: Taste sagt „%s“" % [label, verb])
		if verb.is_empty():
			var night := use.night != null and use.night.wants_key()
			var known := [m.verb(), m.stand(), m.pose(), use.distance(), night, _modes.mode]
			print("  stumm: %s" % [known])
			return
		_press(KEY_F)
		await _wait(0.8)
		_check(int(m.stand()[1]) != before, "%s: läuft" % label)
		var from := Time.get_ticks_msec()
		while m.moving() and Time.get_ticks_msec() - from < 60000:
			await get_tree().process_frame
		if k == 0 and not m.parts.is_empty():
			var part := m.parts.values()[-1][0] as Node3D
			_look(xf * (at + Vector3.UP * 1.9), part.global_position)
			await _wait(0.8)
			await _save("geraet_%s_%s" % [m.key.get_file(), m.label()])
			_modes.avatar.camera.make_current()
		await _wait(1.0)


func _raeume() -> void:
	await _clock(NIGHT)
	for r: Array in ROOMS:
		var xf := _site(r[1])
		if _here(xf).length() > 60.0 or _room(xf) == null:
			await _arrive(xf, "kraftwerk/kw_" + str(r[1]))
		_stand(xf, r[2] - Vector3.UP * 1.6)
		_modes.avatar.visible = false
		_look(xf * (r[2] as Vector3), xf * (r[3] as Vector3))
		await _wait(3.0)
		await _save("raum_" + str(r[0]))
	_modes.avatar.visible = true
