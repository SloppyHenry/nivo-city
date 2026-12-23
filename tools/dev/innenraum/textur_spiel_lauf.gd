extends "res://tools/dev/innenraum/wohnung_spiel_lauf.gd"
## Sequence for [code]textur_spiel.gd[/code].

const OUT := "res://.tmp/shots/textur/%s.png"
const DIM := 0.35
## Name -> [wall, floor].
const LOOKS: Dictionary = {
	"stube": ["wand_beton", "boden_dielen"],
	"loft": ["wand_ziegel", "boden_parkett"],
	"nacht": ["wand_nachtblau", "boden_teppich"],
	"kueche": ["wand_beton", "boden_fliese"],
	"holz": ["wand_holz", "boden_beton"],
}
## Rugs to look at in the start home, next to each other.
const RUGS: Array[String] = ["teppich_billig", "teppich_rot"]
## [piece, distance from the left wall, distance from the window wall, quarter turns]; negative
## distances count from the opposite wall.
const PIECES: Array = [
	["teppich_rot", 2.2, 2.0, 0],
	["cafetisch_niedrig", 2.2, 2.0, 0],
	["sofa_3sitzer_terrakotta", 2.2, 0.7, 2],
	["stehlampe_bogen", 0.5, 0.6, 0],
	["sessel_blau", 0.6, 2.2, 1],
	["pflanze_monstera", -0.5, 0.5, 0],
	["buecherregal_breit", -0.3, 2.2, 3],
]


func start() -> void:
	if not await _boot():
		print("TEXTUR ERGEBNIS FEHLER: Welt nicht bereit")
		return
	var site := _site_of(MODELS[0])
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await _neighbours(site)
	await _to_floor(site, maxi(_game.streamer.room_of(site).model.floors - 2, 1))
	for nr: int in _open_doors(site):
		if await _enter(site, nr):
			break
	if not _game.flats.is_inside():
		print("TEXTUR ERGEBNIS FEHLER: keine Wohnung")
		return
	await _images(_game.flats.room())
	await _leave()
	await _start_home()
	print("TEXTUR ERGEBNIS fertig")


func _to_floor(site: int, level: int) -> void:
	var s := _game.streamer
	var door := s.door_world(site)
	_modes.put(Vector2(door.x, door.z), 0.0, 1)
	await _wait(2.0)
	await _until(func() -> bool: return s.room_of(site) != null)
	s.request_floor(site, level)
	await _until(func() -> bool: return s.room_of(site).current_floor == level)
	print("Etage ", level)


## Numbers of the apartments on the current floor that may be entered.
func _open_doors(site: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var r := _game.streamer.room_of(site)
	for d: Dictionary in FlatDoors.of(r.model, r.current_floor):
		var adr := FlatDoors.address(_game._ids[site], r.current_floor, int(d["nr"]))
		if FlatInfo.can_enter(_game.flats.info_of(adr)):
			out.append(int(d["nr"]))
	return out


func _enter(site: int, nr: int) -> bool:
	var av := _modes.avatar
	var r := _game.streamer.room_of(site)
	for d: Dictionary in FlatDoors.of(r.model, r.current_floor):
		if int(d["nr"]) != nr:
			continue
		var at := r.to_global((d["pos"] as Vector3) + Vector3(0, r.floor_y(r.current_floor), 0))
		av.position = at - (r.global_basis * (d["rein"] as Vector3)).normalized() * 1.4
	await _wait(1.0)
	var here := _game.flats.door_at(site, _game._ids[site], av.position)
	if here.is_empty():
		return false
	_game.flats.key("F", here, av)
	await _until(func() -> bool: return _game.flats.is_inside() and not _game.flats.busy)
	return _game.flats.is_inside()


func _leave() -> void:
	_game.flats.leave(_modes.avatar)
	await _until(func() -> bool: return not _game.flats.is_inside() and not _game.flats.busy)


## Low apartments that reach into neighbouring houses, with those shown (a) and hidden (b).
func _neighbours(site: int) -> void:
	await _to_floor(site, FLOOR)
	var shown := 0
	for nr: int in _open_doors(site):
		if shown >= 2 or not await _enter(site, nr):
			break
		var others := _game.flats._neighbours
		print("TEXTUR Nachbarn Wohnung %d: %d" % [nr, others._hits.size()])
		if others.found():
			shown += 1
			var flat := _game.flats.room()
			var size: Vector3 = (flat.model as InteriorFlatModel).plan["size"]
			var cam := _camera(flat, Vector3(size.x * 0.5, 2.0, 0.6), size * Vector3(0.5, 0.4, 1.0))
			others.set_shown(true)
			await _wait(0.6)
			await _save("nachbar_%d_a" % nr)
			others.set_shown(false)
			await _wait(0.6)
			await _save("nachbar_%d_b" % nr)
			cam.free()
		await _leave()
		await _until(
			func() -> bool:
				return (
					_game.streamer.room_of(site) != null
					and _game.streamer.room_of(site).current_floor == FLOOR
				)
		)


func _camera(room: Node3D, at: Vector3, goal: Vector3) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = 68.0
	room.add_child(cam)
	cam.position = at
	cam.look_at(room.to_global(goal), Vector3.UP)
	cam.make_current()
	return cam


## The own start home (an authored room, no bought apartment) with the same surfaces.
func _start_home() -> void:
	var home := _game.home
	home.go_home(_modes.avatar, {}, "")
	await _until(func() -> bool: return home.is_inside() and not home.busy)
	await _wait(1.5)
	var room := home.room()
	if room == null:
		print("TEXTUR Startwohnung FEHLER")
		return
	var box := room.model.inside
	room.set_ceiling_visible(false)
	_camera(room, Vector3(box.end.x - 0.5, 3.4, 0.0), Vector3(box.position.x + 1.5, 0.6, 0.0))
	var base := home.furnishing.state()
	for id: String in ["loft", "stube"]:
		var st := base.duplicate(true)
		st["wand"] = LOOKS[id][0]
		st["boden"] = LOOKS[id][1]
		for textured: bool in [false, true]:
			HomeSurfaceLook.enabled = textured
			home.furnishing.apply(room, st)
			await _wait(0.8)
			await _save("start_%s_%s" % [id, "b" if textured else "a"])
	var with_rugs := base.duplicate(true)
	with_rugs["boden"] = LOOKS["stube"][1]
	for i: int in RUGS.size():
		(with_rugs["moebel"] as Array).append(
			{"uid": "r%d" % i, "teil": RUGS[i], "x": 0.0, "y": 0.05, "z": 1.4 - 2.8 * i, "rot": 0}
		)
	home.furnishing.apply(room, with_rugs)
	await _wait(0.8)
	await _save("start_teppiche")
	print("TEXTUR Startwohnung ", home.model_key, " ", box)


func _images(flat: InteriorRoom) -> void:
	var plan := (flat.model as InteriorFlatModel).plan
	var size: Vector3 = plan["size"]
	print("Wohnung ", size, " ", plan["rooms"])
	var big := Rect2()
	for room: Dictionary in plan["rooms"]:
		if (room["rect"] as Rect2).get_area() > big.get_area():
			big = room["rect"]
	var frame := Node3D.new()
	frame.position = Vector3(size.x * 0.5, FlatHome.RAISE, size.z * 0.5)
	flat.add_child(frame)
	_modes.avatar.visible = false
	var goal := Vector3(big.position.x + big.size.x * 0.35, 0.9, big.end.y - 1.0)
	_camera(flat, Vector3(big.end.x - 0.45, 1.95, big.position.y + 0.45), goal)
	var furn := HomeFurnishing.new()
	for id: String in LOOKS:
		for textured: bool in [false, true]:
			HomeSurfaceLook.enabled = textured
			furn.apply(flat, _stand(LOOKS[id] as Array, big, size), frame)
			var tag := "%s_%s" % [id, "b" if textured else "a"]
			await _wait(0.8)
			await _save(tag + "_hell")
			var lights := flat.find_children("*", "OmniLight3D", true, false)
			for l: Node in lights:
				(l as OmniLight3D).light_energy *= DIM
			await _wait(0.4)
			await _save(tag + "_gedimmt")
			for l: Node in lights:
				(l as OmniLight3D).light_energy /= DIM
	HomeSurfaceLook.enabled = true
	await _frame_times(furn, flat, _stand(LOOKS["loft"] as Array, big, size), frame)
	await _editor(furn, flat, _stand(LOOKS["loft"] as Array, big, size), frame, size)


## Median frame time of the same view without and with textures, in turns.
func _frame_times(furn: HomeFurnishing, flat: InteriorRoom, st: Dictionary, frame: Node3D) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := flat.get_viewport().get_viewport_rid()  # the 3D picture, not the window
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var times := {false: [], true: []}
	var gpu := {false: [], true: []}
	for turn: int in 10:
		var on := turn % 2 == 1
		HomeSurfaceLook.enabled = on
		furn.apply(flat, st, frame)
		await _wait(0.6)
		for i: int in 100:
			var from := Time.get_ticks_usec()
			await get_tree().process_frame
			(times[on] as Array).append((Time.get_ticks_usec() - from) / 1000.0)
			(gpu[on] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	for on: bool in [false, true]:
		(times[on] as Array).sort()
		(gpu[on] as Array).sort()
		var tag := "mit" if on else "ohne"
		print("TEXTUR Zeit %s: Bild %.2f ms, GPU %.2f ms" % [tag, times[on][250], gpu[on][250]])
	HomeSurfaceLook.enabled = true


## The furnishing editor in the apartment, from two sides, with its floor catalog.
func _editor(
	furn: HomeFurnishing, flat: InteriorRoom, st: Dictionary, frame: Node3D, size: Vector3
) -> void:
	st["typ"] = "wohnung:probe"
	st["waende"] = [{"uid": "w1", "x0": -1.0, "z0": 0.5, "x1": -1.0, "z1": 3.0, "art": "voll"}]
	furn.apply(flat, st, frame)
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	var inner := Vector2(size.x - 2.0 * FlatHome.WALL, size.z - 2.0 * FlatHome.WALL)
	editor.set_meta(&"rahmen", {"frame": frame, "size": inner, "hoehe": size.y})
	editor.open(flat, _modes.avatar, hud, furn.state(), 5000)
	await _wait(1.5)
	await _save("editor_1")
	_list_strangers(flat, size)
	editor.set_tool(&"flaeche")
	editor.ctx.cam.turn(180.0)
	await _wait(1.5)
	await _save("editor_2")
	editor.close()


## Prints what is still visible inside the apartment's box without belonging to it.
func _list_strangers(flat: InteriorRoom, size: Vector3) -> void:
	var box := AABB(Vector3.ZERO, size)
	for n: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if flat.is_ancestor_of(gi) or not gi.is_visible_in_tree():
			continue
		var mmi := gi as MultiMeshInstance3D
		var xfs: Array[Transform3D] = [gi.global_transform]
		var bounds := gi.get_aabb()
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			bounds = mmi.multimesh.mesh.get_aabb()
			xfs.clear()
			for i: int in mmi.multimesh.instance_count:
				xfs.append(mmi.global_transform * mmi.multimesh.get_instance_transform(i))
		for xf: Transform3D in xfs:
			if InteriorCityShell.boxes_meet(flat.global_transform, box, xf, bounds):
				print("TEXTUR Fremd ", gi.get_path(), " ", bounds)
				break


func _stand(look: Array, big: Rect2, size: Vector3) -> Dictionary:
	var pieces: Array = []
	for i: int in PIECES.size():
		var p := PIECES[i] as Array
		var x := float(p[1])
		var wx := big.position.x + x if x > 0.0 else big.end.x + x
		var wz := big.end.y - float(p[2])
		(
			pieces
			. append(
				{
					"uid": str(i),
					"teil": p[0],
					"x": wx - size.x * 0.5,
					"y": 0.05,
					"z": wz - size.z * 0.5,
					"rot": p[3],
				}
			)
		)
	return {"wand": look[0], "boden": look[1], "moebel": pieces}


func _save(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(OUT % label)
	print("Saved: ", label)
