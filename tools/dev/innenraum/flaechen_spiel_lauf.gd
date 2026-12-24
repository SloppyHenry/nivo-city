extends "res://tools/dev/innenraum/textur_spiel_lauf.gd"
## Sequence for [code]flaechen_spiel.gd[/code].

const FLOORS: Array[String] = [
	"boden_fliese", "boden_beton", "boden_parkett", "boden_teppich", "boden_dielen", "boden_marmor"
]
const WALLS: Array[String] = ["wand_beton", "wand_ziegel", "wand_nachtblau", "wand_holz"]
const CEILINGS: Array[String] = [
	"decke_weiss", "decke_nacht", "decke_holz", "decke_kassette", "decke_beton"
]
var _editor_node: HomeEditor
var _furn := HomeFurnishing.new()
var _flat: InteriorRoom
var _frame: Node3D


func _images(flat: InteriorRoom) -> void:
	_flat = flat
	_modes.avatar.visible = false
	var plan := (flat.model as InteriorFlatModel).plan
	var size: Vector3 = plan["size"]
	_frame = Node3D.new()
	_frame.position = Vector3(size.x * 0.5, FlatHome.RAISE, size.z * 0.5)
	flat.add_child(_frame)
	var least: Vector2 = flat.model.entry["min"]
	var address := str(flat.model.entry["adresse"])
	var st := HomeRules.view({}, "x", FlatHome.model_of(address, least))
	print("FLAECHEN Wohnung ", st.get("typ"), " ", size)
	st["waende"] = [
		{"uid": "w1", "x0": -1.0, "z0": 1.5, "x1": 1.0, "z1": 1.5, "art": "voll", "tuer": ""}
	]
	st["flaechen"] = _mixed(HomeRules.surface_areas(st))
	_furn.apply(flat, st, _frame)
	for i: int in (plan["rooms"] as Array).size():
		var r: Rect2 = plan["rooms"][i]["rect"]
		var from := Vector3(r.end.x - 0.4, 1.7, r.end.y - 0.4)
		var to := Vector3(r.position.x + 0.3, 1.9, r.position.y + 0.3)
		var cam := _camera(flat, from, to)
		cam.fov = 90.0
		await _wait(0.8)
		await _save("f_raum_%d" % i)
		cam.free()
	await _choose(st, size)


## Every room and wall something else.
func _mixed(areas: Dictionary) -> Dictionary:
	var out := {}
	for r: Dictionary in areas["raeume"]:
		var nr := int(r["nr"])
		out["boden:r%d" % nr] = FLOORS[nr % FLOORS.size()]
		out["decke:r%d" % nr] = CEILINGS[nr % CEILINGS.size()]
	var i := 0
	for w: Dictionary in areas["waende"]:
		out[str(w["key"])] = WALLS[i % WALLS.size()]
		i += 1
	print("FLAECHEN ", areas["raeume"].size(), " Räume, ", i, " Wände")
	return out


func _choose(st: Dictionary, size: Vector3) -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	_editor_node = HomeEditor.new()
	add_child(_editor_node)
	var inner := Vector2(size.x - 2.0 * FlatHome.WALL, size.z - 2.0 * FlatHome.WALL)
	_editor_node.set_meta(&"rahmen", {"frame": _frame, "size": inner, "hoehe": size.y})
	_editor_node.action_requested.connect(
		func(a: Dictionary) -> void: print("FLAECHEN Aktion ", JSON.stringify(a))
	)
	_editor_node.open(_flat, _modes.avatar, hud, st, 5000)
	_editor_node.set_tool(&"flaeche")
	await _wait(1.5)
	await _save("f_editor_0")
	var tool := _editor_node.tool as HomeToolSurface
	var middle := _editor_node.ctx.cam.get_viewport().get_visible_rect().size * Vector2(0.42, 0.42)
	for pair: Array in [["boden_neon", "boden"], ["wand_cyber", "wand"], ["decke_nacht", "decke"]]:
		tool.choose(pair[0])
		var from := Time.get_ticks_usec()
		tool.motion(middle)
		print("FLAECHEN Vorschau %.1f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
		print("FLAECHEN ", pair[1], " ", tool._spot, " ", tool.cost(), " ", tool.reason())
		await _wait(0.6)
		await _save("f_editor_%s" % pair[1])
		tool.press(middle, pair[1] == "wand", false)
	_editor_node.close()
	await _wait(0.5)


func _start_home() -> void:
	var home := _game.home
	home.go_home(_modes.avatar, {}, "")
	await _until(func() -> bool: return home.is_inside() and not home.busy)
	await _wait(1.5)
	var room := home.room()
	var st := home.furnishing.state().duplicate(true)
	var areas := HomeRules.surface_areas(st)
	st["flaechen"] = _mixed(areas)
	st["decke"] = "decke_holz"
	home.furnishing.apply(room, st)
	var box := room.model.inside
	var goal := Vector3(box.position.x + 1.5, 1.9, box.end.z - 1.0)
	_camera(room, Vector3(box.end.x - 1.5, 1.7, box.position.z + 1.0), goal).fov = 90.0
	await _wait(0.8)
	await _save("f_start")
	room.set_ceiling_visible(false)
	_camera(room, Vector3(0.0, 9.0, 6.0), Vector3(0.0, 0.0, 0.0))
	await _wait(0.8)
	await _save("f_start_oben")
