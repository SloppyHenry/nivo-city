class_name HomeFurnishing
extends RefCounted
## Renders a server-synced apartment state (`WohnungStand`) inside an [InteriorRoom]:
## wall/floor surface overrides, furniture GLBs (without `_fern` LODs), color variants,
## collision boxes for solid floor items, and lookup for the wall editor trigger.

const ZONES_PATH := "res://resources/interiors/farbzonen.json"
const WALL_CUT_SHADER := preload("res://src/world/interiors/home_wall_cut.gdshader")
const CUSTOM_WALL_THICK := 0.16
const MAX_NEON_ENERGY := 4.2
## Room meta: openings cut into the room's own walls.
const CUTOUTS := &"durchbrueche"

## Surface presets -> [color from NeonPalette, roughness].
static var SURFACES: Dictionary = {
	"wand_spilunke": [NeonPalette.CURB.darkened(0.25), 0.95],
	"wand_beton": [NeonPalette.STONE, 0.9],
	"wand_nachtblau": [NeonPalette.BUILDING_BASE[2], 0.85],
	"wand_violett": [NeonPalette.AMBIENT, 0.8],
	"wand_ziegel": [NeonPalette.LEAF_AUTUMN_DARK, 0.92],
	"wand_holz": [NeonPalette.TREE_TRUNK.lightened(0.2), 0.82],
	"wand_cyber": [NeonPalette.WATER.lightened(0.15), 0.72],
	"wand_edel": [NeonPalette.BUILDING_BASE[1], 0.7],
	"boden_spilunke": [NeonPalette.WASTELAND, 0.95],
	"boden_dielen": [NeonPalette.TREE_TRUNK.lightened(0.12), 0.85],
	"boden_parkett": [NeonPalette.SAND.lightened(0.1), 0.75],
	"boden_beton": [NeonPalette.ASPHALT.lightened(0.15), 0.92],
	"boden_fliese": [NeonPalette.METAL_DARK.lightened(0.12), 0.6],
	"boden_teppich": [NeonPalette.SIDEWALK, 0.98],
	"boden_marmor": [NeonPalette.METAL_DARK, 0.45],
	"boden_neon": [NeonPalette.FOG, 0.55],
	"decke_putz": [NeonPalette.SNOW.darkened(0.55), 0.95],
	"decke_weiss": [NeonPalette.SNOW.darkened(0.35), 0.95],
	"decke_beton": [NeonPalette.STONE, 0.92],
	"decke_holz": [NeonPalette.TREE_TRUNK.lightened(0.2), 0.85],
	"decke_kassette": [NeonPalette.SNOW.darkened(0.35), 0.85],
	"decke_nacht": [NeonPalette.BUILDING_BASE[2], 0.9],
}

## Optional furniture color tints (NeonPalette only).
static var TINTS: Dictionary = {
	"anthrazit": NeonPalette.ASPHALT.lightened(0.22),
	"cyan": NeonPalette.NEON_CYAN.darkened(0.45),
	"pink": NeonPalette.NEON_PINK.darkened(0.45),
	"warm": NeonPalette.LAMP_WARM.darkened(0.45),
	"gruen": NeonPalette.LEAF_SPRING_DARK,
	"violett": NeonPalette.NEON_VIOLET.darkened(0.45),
	"sand": NeonPalette.SAND.lightened(0.25),
}

static var _scenes: Dictionary = {}
## Doors in own walls; their models are 1.0 m (double: 1.8 m) wide and 2.1 m high.
const DOOR_WIDTH := 1.4
const DOOR_HEIGHT := 2.4
const DOOR_MODEL_HEIGHT := 2.1
const DOOR_DOUBLE := "tuer_doppel"

static var _defs: Dictionary = {}
static var _zones: Dictionary = {}
static var _zones_loaded := false

## Parts of the state the nodes are built from; the rest only switches them ([method update]).
const BUILT: Array[String] = [
	"typ", "wand", "boden", "decke", "flaechen", "moebel", "waende", "abriss"
]

## Only the pieces: walls, floors and lights belong to the house ([HouseHome]).
var pieces_only := false
## The editor moved nodes since the last build: the next state builds anew.
var edited := false
## The light switch beside the entrance, null in bought apartments.
var door_switch: Node3D = null
## The piece F is for right now ([HomeUse]); what hangs beside it (car picture, pet notice) waits.
var aimed: Node3D = null
## Spawned nodes by piece `uid`.
var piece_nodes: Dictionary = {}
var _holder: Node3D = null
var _state: Dictionary = {}


## Applies [param state] `{typ, wand, boden, decke, flaechen, moebel}` to [param room]; [param parent]: the
## node at the room centre (default the room's floor; an offset node in a bought apartment).
func apply(room: InteriorRoom, state: Dictionary, parent: Node3D = null) -> void:
	if room == null or room.floor_node() == null or state.is_empty():
		return
	_state = state.duplicate(true)
	_ensure_defs()
	if not pieces_only:
		_apply_surfaces(room, str(state.get("wand", "")), str(state.get("boden", "")))
	_clear_holder()
	_holder = Node3D.new()
	_holder.name = "Einrichtung"
	var body := StaticBody3D.new()
	body.name = "MoebelKollision"
	_holder.add_child(body)
	for entry: Variant in state.get("moebel", []):
		if entry is Dictionary:
			_spawn_piece(entry as Dictionary, body)
	var room_h := (
		float(room.model.room_meta.get("hoehe_raum_m", 2.6)) if room.model != null else 2.6
	)
	var wall_id := str(state.get("wand", "wand_spilunke"))
	for raw_w: Variant in state.get("waende", []):
		if raw_w is Dictionary:
			_spawn_wall(raw_w as Dictionary, wall_id, room_h, body)
	if parent == null:
		door_switch = HomeLights.hang_switch(room, state, _holder)
	(parent if parent != null else room.floor_node()).add_child(_holder)
	_put_goods(room)
	if pieces_only:
		return
	HomeAreas.dress(room, state, _holder.get_parent() as Node3D)
	var shift := parent.position if parent != null else Vector3.ZERO
	_apply_cutouts(room, state.get("abriss", []) as Array, state.get("waende", []) as Array, shift)
	apply_wall_cut(room, float(room.get_meta("wall_cut_ratio", 1.0)), room_h)


## Takes [param state] without building anew if only switches, doors or seats changed.
func update(room: InteriorRoom, state: Dictionary) -> void:
	var standing := _holder != null and is_instance_valid(_holder) and _holder.is_inside_tree()
	var same := standing and room != null and room.is_ancestor_of(_holder) and not edited
	for key: String in BUILT:
		same = same and _state.get(key) == state.get(key)
	if same:
		_state = state.duplicate(true)
	else:
		apply(room, state)


## The things in, on and beside the pieces ([HomeGoods]).
func _put_goods(room: InteriorRoom) -> void:
	for uid: String in piece_nodes:
		var node := piece_nodes[uid] as Node3D
		var teil := str((node.get_meta("piece") as Dictionary).get("teil", ""))
		HomeGoods.put(node, teil, _spot_free.bind(room, node))
		HomeGoods.wind(node, teil)


## Is the floor at [param at] (space of [param node]) clear of walls and other pieces?
func _spot_free(at: Vector3, room: InteriorRoom, node: Node3D) -> bool:
	var spot := node.transform * at
	if not room.contains(_holder.to_global(spot)):
		return false
	for other: Node3D in piece_nodes.values():
		var size := HomeUseAim.footprint(str((other.get_meta("piece") as Dictionary)["teil"]))
		var local := other.transform.affine_inverse() * spot
		var gap := Vector2(absf(local.x), absf(local.z)) - size * 0.5
		if other != node and maxf(gap.x, gap.y) < HomeGoods.BESIDE_ROOM:
			return false
	for w: Dictionary in _state.get("waende", []):
		var a := Vector2(float(w["x0"]), float(w["z0"]))
		var b := Vector2(float(w["x1"]), float(w["z1"]))
		var flat := Vector2(spot.x, spot.z)
		if Geometry2D.get_closest_point_to_segment(flat, a, b).distance_to(flat) < 0.34:
			return false
	return true


## The node with all pieces and own walls of [param room], null without furnishing.
static func holder_of(room: InteriorRoom) -> Node3D:
	return room.find_child("Einrichtung", true, false) as Node3D


func clear() -> void:
	_clear_holder()
	_state = {}


func state() -> Dictionary:
	return _state


## Local position of the editor trigger (wall TV by the entrance, else first wall picture,
## else wand_slot_0, else west wall).
func trigger_local_pos(room: InteriorRoom) -> Vector3:
	for prefix: String in ["fernseher_wand", "wandbild", "bild_poster"]:
		for entry: Variant in _state.get("moebel", []):
			if (
				entry is Dictionary
				and str((entry as Dictionary).get("teil", "")).begins_with(prefix)
			):
				var d := entry as Dictionary
				return Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
	if room != null and room.model != null:
		var slots: Variant = room.model.room_meta.get("wand_slots")
		if slots is Array and not (slots as Array).is_empty():
			var s := (slots as Array)[0] as Dictionary
			return Vector3(
				float(s.get("x_m", -2.4)), float(s.get("z_m", 1.5)), -float(s.get("y_m", 0.0))
			)
	return Vector3(-2.4, 1.5, 0.0)


## Curated albedo/emission color zones from `farbzonen.json` for [param teil].
static func color_zones(teil: String) -> Dictionary:
	if not _zones_loaded:
		_zones_loaded = true
		if FileAccess.file_exists(ZONES_PATH):
			var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ZONES_PATH))
			if raw is Dictionary:
				_zones = raw as Dictionary
	var z: Variant = _zones.get(teil)
	return z as Dictionary if z is Dictionary else {}


## Loads a clean furniture node (without `_fern` meshes), preserving PBR gloss & Neon glow.
static func instantiate_piece(teil: String, farbe: String = "standard") -> Node3D:
	var scene := _scene_of(teil)
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	tidy(node)
	HomeParts.rest(node, teil)
	if farbe != "standard" and not farbe.is_empty():
		_apply_color(node, teil, farbe)
	HomeSurfaceLook.weave(node, teil)
	var hands := ClockHands.of(teil)
	if hands != null:
		node.add_child(hands)
	return HomePieceModel.centred(node, teil)


## Drops the far meshes of a model and tunes its lights and neon.
static func tidy(node: Node3D) -> void:
	_strip_far(node)
	_tune_pbr(node)


func _spawn_piece(d: Dictionary, body: StaticBody3D) -> void:
	var teil := str(d.get("teil", ""))
	var uid := str(d.get("uid", ""))
	var node := instantiate_piece(teil, str(d.get("farbe", "standard")))
	if node == null:
		return
	HomePictures.hang(node, str(d.get("motiv", "")))
	node.name = "Moebel_%s" % uid
	node.position = Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
	node.rotation.y = int(d.get("rot", 0)) * PI * 0.5
	node.set_meta("uid", uid)
	node.set_meta("piece", d.duplicate(true))
	_holder.add_child(node)
	piece_nodes[uid] = node
	_add_collision(d, body)
	if teil.contains("spiegel") and not teil.contains("leuchte"):
		HomeMirror.attach(_holder, d, _defs.get(teil, {}))


func _add_collision(d: Dictionary, body: StaticBody3D) -> void:
	var def: Dictionary = _defs.get(str(d.get("teil", "")), {})
	if str(def.get("montage", "boden")) != "boden":
		return
	var rot := posmod(int(d.get("rot", 0)), 4)
	var w := float(def.get("breite", 0.8))
	var dep := float(def.get("tiefe", 0.8))
	var h := float(def.get("hoehe", 1.0))
	var sx := dep if rot % 2 == 1 else w
	var sz := w if rot % 2 == 1 else dep
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(sx, h, sz)
	cs.shape = box
	cs.position = Vector3(float(d["x"]), float(d["y"]) + h * 0.5, float(d["z"]))
	body.add_child(cs)


## Shows the wallpapers, floors and ceilings of [param state] in the room (editor preview).
static func preview_surfaces(room: InteriorRoom, state: Dictionary) -> void:
	if room == null or room.floor_node() == null:
		return
	_apply_surfaces(room, str(state.get("wand", "")), str(state.get("boden", "")))
	var holder := holder_of(room)
	if holder != null:
		HomeAreas.dress(room, state, holder.get_parent() as Node3D)
	if room.has_meta(CUTOUTS):
		_put_cutouts(room, room.get_meta(CUTOUTS) as Array[Vector4])


static func _apply_surfaces(room: InteriorRoom, wall_id: String, floor_id: String) -> void:
	if room.model == null:
		return
	var roles: Variant = room.model.room_meta.get("lichtrollen")
	if not roles is Dictionary:
		return
	var role_map := roles as Dictionary
	for child: Node in room.floor_node().get_children():
		if not child is MeshInstance3D:
			continue
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null:
				continue
			var role := str(role_map.get(base.resource_name, ""))
			var preset_id := _preset_for_role(role, wall_id, floor_id)
			if not preset_id.is_empty() and SURFACES.has(preset_id):
				mi.set_surface_override_material(s, _surface_mat(preset_id, role))


static func _preset_for_role(role: String, wall_id: String, floor_id: String) -> String:
	if role == "wand" or role == "rahmen" or role == "sockel":
		return wall_id
	if role == "boden" or role == "boden_fuge":
		return floor_id
	return ""


## Sets the wall visibility ratio (`1.0`, `0.5`, `0.1`) on all wall surfaces & custom walls.
static func apply_wall_cut(room: InteriorRoom, ratio: float, room_h: float) -> void:
	if room == null or room.floor_node() == null:
		return
	room.set_meta("wall_cut_ratio", ratio)
	var cut_y := 100.0 if ratio >= 0.99 else HomeEditorSnap.FLOOR_Y + room_h * ratio
	for n: Node in room.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader == WALL_CUT_SHADER:
				sm.set_shader_parameter("cut_y", cut_y)
		if mi.mesh != null:
			for s: int in mi.mesh.get_surface_count():
				var ov := mi.get_surface_override_material(s) as ShaderMaterial
				if ov != null and ov.shader == WALL_CUT_SHADER:
					ov.set_shader_parameter("cut_y", cut_y)
	var holder := holder_of(room)
	if holder != null:
		for child: Node in holder.get_children():
			if child is Node3D and child.has_meta("piece"):
				var p: Dictionary = child.get_meta("piece")
				if not str(p.get("wand", "")).is_empty():
					(child as Node3D).visible = ratio > 0.15


## [param shift]: the pieces' frame in the room mesh (bought apartments start at a corner).
func _apply_cutouts(
	room: InteriorRoom, abriss: Array, waende: Array = [], shift: Vector3 = Vector3.ZERO
) -> void:
	var rects: Array[Vector4] = []
	for raw: Variant in abriss:
		if raw is Dictionary and rects.size() < 16:
			var a := raw as Dictionary
			rects.append(Vector4(float(a["x0"]), float(a["z0"]), float(a["x1"]), float(a["z1"])))
	for raw: Variant in waende:
		if not raw is Dictionary or rects.size() >= 16:
			continue
		var w := raw as Dictionary
		var art := str(w.get("art", "voll"))
		if art != "tuer" and art != "fenster":
			continue
		rects.append(_opening_rect(w))
	for i: int in rects.size():
		rects[i] += Vector4(shift.x, shift.z, shift.x, shift.z)
	room.set_meta(CUTOUTS, rects)
	_put_cutouts(room, rects)


## Sets the openings [param found] on all walls of the room itself.
static func _put_cutouts(room: InteriorRoom, found: Array[Vector4]) -> void:
	var count := found.size()
	var rects := found.duplicate()
	while rects.size() < 16:
		rects.append(Vector4.ZERO)
	for child: Node in room.floor_node().get_children():
		if not child is MeshInstance3D:
			continue
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var sm := mi.get_surface_override_material(s) as ShaderMaterial
			if sm != null and sm.shader == WALL_CUT_SHADER:
				sm.set_shader_parameter("cutout_count", count)
				sm.set_shader_parameter("cutouts", rects)


## Cut in the room's own walls for the door or window of wall [w]: only its opening. The whole
## wall line would also cut the outer wall it ends at.
func _opening_rect(w: Dictionary) -> Vector4:
	var a := Vector2(float(w["x0"]), float(w["z0"]))
	var b := Vector2(float(w["x1"]), float(w["z1"]))
	var mid := (a + b) * 0.5
	var horiz := absf(b.x - a.x) >= absf(b.y - a.y)
	var id := str(w.get("tuer", ""))
	var width := float((_defs.get(id, {}) as Dictionary).get("breite", 1.0))
	if str(w.get("art", "")) == "tuer":
		width = door_width(id, (b - a).length())
	var half := minf(width, (b - a).length()) * 0.5
	var box := Vector2(half, 0.22) if horiz else Vector2(0.22, half)
	return Vector4(mid.x - box.x, mid.y - box.y, mid.x + box.x, mid.y + box.y)


func _spawn_wall(w: Dictionary, wall_id: String, room_h: float, body: StaticBody3D) -> void:
	var x0 := float(w["x0"])
	var z0 := float(w["z0"])
	var x1 := float(w["x1"])
	var z1 := float(w["z1"])
	var art := str(w.get("art", "voll"))
	var uid := str(w["uid"])
	if art == "tuer":
		_spawn_door_wall(w, wall_id, room_h, body)
		return
	if art == "fenster":
		_spawn_window_wall(w, wall_id, room_h, body)
		return
	var h := 1.15 if art == "halb" else room_h
	# Half a thickness past both ends, so two walls meeting in a corner close it.
	var horiz := absf(x1 - x0) >= absf(z1 - z0)
	var sx := absf(x1 - x0) + CUSTOM_WALL_THICK if horiz else CUSTOM_WALL_THICK
	var sz := CUSTOM_WALL_THICK if horiz else absf(z1 - z0) + CUSTOM_WALL_THICK
	_add_wall_box(
		"Wand_%s" % uid,
		Vector3((x0 + x1) * 0.5, HomeEditorSnap.FLOOR_Y + h * 0.5, (z0 + z1) * 0.5),
		Vector3(sx, h, sz),
		wall_id,
		uid,
		body
	)


## Opening of door [param id] in a wall segment [param span] long: as wide as the inner doors
## of the rooms (`interior/masse.rs`), in a shorter segment as wide as fits.
static func door_width(id: String, span: float) -> float:
	return _model_width(id) if id == DOOR_DOUBLE else clampf(span, 1.0, DOOR_WIDTH)


static func _model_width(id: String) -> float:
	return 1.8 if id == DOOR_DOUBLE else 1.0


func _spawn_door_wall(w: Dictionary, wall_id: String, room_h: float, body: StaticBody3D) -> void:
	var x0 := float(w["x0"])
	var z0 := float(w["z0"])
	var x1 := float(w["x1"])
	var z1 := float(w["z1"])
	var uid := str(w["uid"])
	var tuer_id := str(w.get("tuer", "tuer_holz_glatt"))
	var horiz := absf(x1 - x0) >= absf(z1 - z0)
	var span := absf(x1 - x0) if horiz else absf(z1 - z0)
	var door_w := door_width(tuer_id, span)
	var door_h := minf(DOOR_HEIGHT, room_h - 0.1)
	var side := maxf((span - door_w) * 0.5, 0.0)
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	if side > 0.04:
		_add_side_walls(w, side, room_h, wall_id, body)
	var top_h := room_h - door_h
	if top_h > 0.05:
		var sz_t := (
			Vector3(door_w, top_h, CUSTOM_WALL_THICK)
			if horiz
			else Vector3(CUSTOM_WALL_THICK, top_h, door_w)
		)
		_add_wall_box(
			"Wand_%s_t" % uid,
			Vector3(cx, HomeEditorSnap.FLOOR_Y + door_h + top_h * 0.5, cz),
			sz_t,
			wall_id,
			uid,
			null
		)
	var door_node := instantiate_piece(tuer_id)
	if door_node != null:
		door_node.name = "Tuer_%s" % uid
		door_node.position = Vector3(cx, HomeEditorSnap.FLOOR_Y, cz)
		door_node.rotation.y = 0.0 if horiz else PI * 0.5
		door_node.scale = Vector3(door_w / _model_width(tuer_id), door_h / DOOR_MODEL_HEIGHT, 1.0)
		_holder.add_child(door_node)


func _spawn_window_wall(w: Dictionary, wall_id: String, room_h: float, body: StaticBody3D) -> void:
	var x0 := float(w["x0"])
	var z0 := float(w["z0"])
	var x1 := float(w["x1"])
	var z1 := float(w["z1"])
	var uid := str(w["uid"])
	var win_id := str(w.get("tuer", "fenster_gross_6"))
	var def: Dictionary = _defs.get(win_id, {})
	var win_w := float(def.get("breite", 1.0))
	var win_h := minf(float(def.get("hoehe", 1.0)), room_h - 1.1)
	var sill_h := 0.95
	var horiz := absf(x1 - x0) >= absf(z1 - z0)
	var span := absf(x1 - x0) if horiz else absf(z1 - z0)
	var side := maxf((span - win_w) * 0.5, 0.0)
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	if side > 0.04:
		_add_side_walls(w, side, room_h, wall_id, body)
	var sz_bot := (
		Vector3(win_w, sill_h, CUSTOM_WALL_THICK)
		if horiz
		else Vector3(CUSTOM_WALL_THICK, sill_h, win_w)
	)
	_add_wall_box(
		"Wand_%s_bot" % uid,
		Vector3(cx, HomeEditorSnap.FLOOR_Y + sill_h * 0.5, cz),
		sz_bot,
		wall_id,
		uid,
		body
	)
	var top_y := sill_h + win_h
	var top_h := room_h - top_y
	if top_h > 0.05:
		var sz_t := (
			Vector3(win_w, top_h, CUSTOM_WALL_THICK)
			if horiz
			else Vector3(CUSTOM_WALL_THICK, top_h, win_w)
		)
		_add_wall_box(
			"Wand_%s_t" % uid,
			Vector3(cx, HomeEditorSnap.FLOOR_Y + top_y + top_h * 0.5, cz),
			sz_t,
			wall_id,
			uid,
			null
		)
	var win_node := instantiate_piece(win_id)
	if win_node != null:
		win_node.name = "Fenster_%s" % uid
		win_node.position = Vector3(cx, HomeEditorSnap.FLOOR_Y + sill_h, cz)
		win_node.rotation.y = 0.0 if horiz else PI * 0.5
		_holder.add_child(win_node)


## The two wall pieces beside a door or window, [side] m each, in wall [w] ({x0, z0, x1, z1,
## uid}); each reaches half a thickness past its wall end, so corners close.
func _add_side_walls(
	w: Dictionary, side: float, room_h: float, wall_id: String, body: StaticBody3D
) -> void:
	var a := Vector2(float(w["x0"]), float(w["z0"]))
	var b := Vector2(float(w["x1"]), float(w["z1"]))
	var horiz := absf(b.x - a.x) >= absf(b.y - a.y)
	var lo := minf(a.x, b.x) if horiz else minf(a.y, b.y)
	var hi := maxf(a.x, b.x) if horiz else maxf(a.y, b.y)
	var mid := (a + b) * 0.5
	var half := CUSTOM_WALL_THICK * 0.5
	var length := side + half
	var y := HomeEditorSnap.FLOOR_Y + room_h * 0.5
	var size := (
		Vector3(length, room_h, CUSTOM_WALL_THICK)
		if horiz
		else Vector3(CUSTOM_WALL_THICK, room_h, length)
	)
	var uid := str(w["uid"])
	for i: int in 2:
		var m := lo - half + length * 0.5 if i == 0 else hi + half - length * 0.5
		var pos := Vector3(m, y, mid.y) if horiz else Vector3(mid.x, y, m)
		_add_wall_box("Wand_%s_%s" % [uid, "ab"[i]], pos, size, wall_id, uid, body)


func _add_wall_box(
	nm: String, pos: Vector3, sz: Vector3, wall_id: String, uid: String, body: StaticBody3D
) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var box := BoxMesh.new()
	box.size = sz
	mi.mesh = box
	mi.position = pos
	mi.material_override = own_wall_material(wall_id, pos)
	mi.set_meta("wall_uid", uid)
	_holder.add_child(mi)
	if body != null:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = sz
		cs.shape = shape
		cs.position = pos
		body.add_child(cs)


## Wallpaper [param wall_id] on a piece of an own wall centred at [param pos].
static func own_wall_material(wall_id: String, pos: Vector3) -> ShaderMaterial:
	var sm := _wall_cut_mat(wall_id, "wand")
	sm.set_shader_parameter("base_y", pos.y)
	sm.set_shader_parameter("surf_offset", pos)
	return sm


## Material of surface [param preset_id] on a [param kind] (wand, boden, decke).
static func surface_material(preset_id: String, kind: String) -> Material:
	return _surface_mat(preset_id, kind)


static func _surface_mat(preset_id: String, role: String) -> Material:
	if role == "wand" or role == "rahmen" or role == "sockel":
		return _wall_cut_mat(preset_id, role)
	var spec: Array = SURFACES[preset_id]
	if HomeSurfaceLook.has(preset_id):
		return HomeSurfaceLook.floor_material(preset_id, float(spec[1]))
	var mat := StandardMaterial3D.new()
	var col: Color = spec[0]
	mat.albedo_color = col.darkened(0.22) if role == "boden_fuge" else col
	mat.roughness = float(spec[1])
	return mat


static func _wall_cut_mat(preset_id: String, role: String) -> ShaderMaterial:
	var spec: Array = SURFACES.get(preset_id, [NeonPalette.STONE, 0.88])
	var col: Color = spec[0]
	if role == "rahmen" or role == "sockel":
		col = col.darkened(0.35)
	var sm := ShaderMaterial.new()
	sm.shader = WALL_CUT_SHADER
	sm.set_shader_parameter("albedo_col", col)
	sm.set_shader_parameter("rim_col", NeonPalette.NEON_CYAN)
	sm.set_shader_parameter("rough", float(spec[1]))
	sm.set_shader_parameter("cut_y", 100.0)
	if role == "wand" and HomeSurfaceLook.has(preset_id):
		HomeSurfaceLook.put(sm, preset_id)
	return sm


static func _scene_of(teil: String) -> PackedScene:
	if not _scenes.has(teil):
		var path := HomePieceModel.path(teil)
		_scenes[teil] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[teil] as PackedScene


static func _strip_far(root: Node) -> void:
	for child: Node in root.find_children("*_fern", "", true, false):
		child.free()


## Normalizes GLB lights while keeping PBR roughness, metallic, clearcoat and rich Neon glow.
static func _tune_pbr(root: Node) -> void:
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		light.light_energy = InteriorModel.SLOT_ENERGY
		light.omni_range = InteriorModel.SLOT_RANGE
		light.shadow_enabled = false
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if (
				mat != null
				and mat.emission_enabled
				and mat.emission_energy_multiplier > MAX_NEON_ENERGY
			):
				var copy := mat.duplicate() as StandardMaterial3D
				copy.emission_energy_multiplier = MAX_NEON_ENERGY
				mi.set_surface_override_material(s, copy)


static func _apply_color(root: Node, teil: String, farbe: String) -> void:
	var zones := color_zones(teil)
	var parts := farbe.split("|")
	var alb_str := parts[0] if parts.size() >= 1 else ""
	var neo_str := parts[1] if parts.size() >= 2 else ""
	if zones.is_empty():
		if TINTS.has(alb_str):
			_tint_node(root, TINTS[alb_str] as Color)
		elif alb_str.begins_with("#"):
			_tint_node(root, Color.from_string(alb_str, NeonPalette.UI_TEXT))
		return
	var alb_mats := _zone_materials(zones, "albedo")
	var neo_mats := _zone_materials(zones, "emission")
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base := mi.get_active_material(s) as StandardMaterial3D
			if base == null:
				continue
			var mname := TintedTile.plain_name(base)
			if not neo_str.is_empty() and neo_mats.has(mname):
				var copy := base.duplicate() as StandardMaterial3D
				var c := Color.from_string(neo_str, NeonPalette.NEON_CYAN)
				copy.albedo_color = c
				copy.emission = c
				mi.set_surface_override_material(s, copy)
			elif not alb_str.is_empty() and alb_mats.has(mname):
				var copy := base.duplicate() as StandardMaterial3D
				var c := Color.from_string(alb_str, TintedTile.color_of(base))
				copy.albedo_color = TintedTile.albedo_for(base, c)
				mi.set_surface_override_material(s, copy)


static func _zone_materials(zones: Dictionary, typ: String) -> Dictionary:
	var out := {}
	for z: Variant in zones.values():
		if z is Dictionary and str((z as Dictionary).get("typ", "")) == typ:
			var mats: Variant = (z as Dictionary).get("materialien")
			if mats is Dictionary:
				for mat_name: Variant in (mats as Dictionary).values():
					out[str(mat_name)] = true
	return out


static func _tint_node(root: Node, tint: Color) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base := mi.get_active_material(s) as StandardMaterial3D
			if base == null or base.emission_enabled:
				continue
			var copy := base.duplicate() as StandardMaterial3D
			var c := TintedTile.color_of(base).lerp(tint, 0.55)
			copy.albedo_color = TintedTile.albedo_for(base, c)
			mi.set_surface_override_material(s, copy)


static func _ensure_defs() -> void:
	if not _defs.is_empty():
		return
	for item: Variant in HomeRules.catalog().get("moebel", []):
		if item is Dictionary:
			_defs[str((item as Dictionary)["id"])] = item


func _clear_holder() -> void:
	piece_nodes.clear()
	door_switch = null
	aimed = null
	if _holder != null and is_instance_valid(_holder):
		if _holder.get_parent() != null:
			_holder.get_parent().remove_child(_holder)
		_holder.queue_free()
	_holder = null
