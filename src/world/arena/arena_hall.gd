class_name ArenaHall
extends Node3D
## The hall of one [Arena]: loads the model in the background, shows its sections as the
## camera needs them, and carries the floors and walls for the player ([method holds]).
##
## The model has one mesh per section `arena_<section>` with a collision mesh of its own,
## `_fern` meshes for the distance and one mesh per LED wall `led_<place>`. Lists at its root:
## `led_json` [{knoten, motiv}], `plaetze_json` [{art, x, y, z, grad}] and `licht_json`
## [{x, y, z, farbe, reichweite_m, abschnitt}] (Blender axes).

signal built

const PREFIX := "arena_"
const FAR := "_fern"
## From here on (m from the hull) the far meshes stand in; further than this the sections end.
const FAR_M := 160.0
const YARD_M := 160.0
const FOYER_M := 120.0
const RING_M := 60.0
const PLACE_WALLS_M := 260.0
const SLACK_M := 8.0
## Hall and foyer in the hall's space (x, z), the same with the way around the stands only,
## and the edge of the rooms behind the stage.
const HOUSE := Rect2(-51.0, -68.0, 102.0, 124.0)
const HULL := Rect2(-51.0, -48.0, 102.0, 104.0)
const BACK_Z := 38.5
## The lot counts as inside for the player's steps, up to this far from its edge (m).
const RIM := 2.0
const ROOF_Y := 48.0
const OUTSIDE_BRIGHT := 1.5
const INSIDE_BRIGHT := 1.15
const LAMP_FADE_M := 90.0
## Energy of a lamp that reaches [constant LAMP_REACH] m; it grows with the square of the reach,
## so high halls get as bright as low rooms.
const LAMP_ENERGY := 2.2
const LAMP_REACH := 7.0
## The list of seats gives the height one sits at, the figures stand on the floor (m).
const SEAT_Y := 0.45
## Where the audience sits: stands and boxes, not foyer, corridors or dressing rooms (x, z).
const STANDS := Rect2(-37.0, -37.0, 74.0, 74.0)
## Small parts without a section of their own.
const INDOORS: Array[String] = ["foyer", "foyer_glas", "umgang", "saal", "rang", "vip", "backstage"]
const PARTS_OF := {"aufzug": "backstage", "tuer": "huelle"}
var walls: Array[BandWall] = []
var light: ArenaLight
## Seats taken by players (cushions, in the hall), set by [ArenaPlaces].
var taken: Callable = func() -> PackedVector3Array: return PackedVector3Array()
## Trusses that come down with their lamps, by row: {"hub" (m), "knoten"}.
var trusses: Dictionary[String, Dictionary] = {}
## Seats: x, y, z in the hall and degrees about y (0 looks to -z).
var seats := PackedVector4Array()
## Sections by name without prefix: "foyer", "huelle", "huelle_fern" …
var sections: Dictionary[String, Array] = {}
var _shown: Dictionary[String, bool] = {}
var _path := ""


## A hall at [param xf] from the scene file [param path].
static func create(xf: Transform3D, path: String) -> ArenaHall:
	var out := ArenaHall.new()
	out.name = "Konzertarena"
	out.transform = xf
	out._path = path
	ResourceLoader.load_threaded_request(path, "PackedScene")
	return out


func is_built() -> bool:
	return _path.is_empty()


func _process(delta: float) -> void:
	if not is_built():
		_wait_for_model()
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		show_for(local(cam.global_position))
	for wall: BandWall in walls:
		if wall.node.visible:
			wall.advance(delta)


func _wait_for_model() -> void:
	var state := ResourceLoader.load_threaded_get_status(_path)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var scene: PackedScene = null
	if state == ResourceLoader.THREAD_LOAD_LOADED:
		scene = ResourceLoader.load_threaded_get(_path) as PackedScene
	if scene == null:
		push_warning("Arena: %s cannot be loaded" % _path)
		set_process(false)
		return
	build(scene.instantiate() as Node3D)


## Takes over the model [param root].
func build(root: Node3D) -> void:
	_path = ""
	var extras := GlbMeta.extras(root)
	add_child(root)
	seats = read_seats(extras.get("plaetze_json", ""))
	var motifs := {}
	for w: Dictionary in _list(extras.get("led_json", "")):
		motifs[str(w["knoten"])] = str(w["motiv"])
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		_sort_in(n as MeshInstance3D, motifs)
	for n: Node in root.find_children("*", "CollisionShape3D", true, false):
		var shape := (n as CollisionShape3D).shape as ConcavePolygonShape3D
		if shape != null:
			shape.backface_collision = true
	light = ArenaLight.new()
	add_child(light)
	var lamps := light.by_section()
	for section: String in lamps:
		for lamp: OmniLight3D in lamps[section]:
			_add_to(section, lamp)
	var rails := ArenaFinish.railing(sections.get("foyer", []))
	add_child(rails)
	_add_to("foyer", rails)
	for l: Dictionary in _list(extras.get("licht_json", "")):
		_add_to(str(l["abschnitt"]), _lamp(l))
	var yard := ArenaYard.create(_list(extras.get("fahrzeuge_json", "")))
	add_child(yard)
	_add_to("lieferhof", yard)
	_furnish(ArenaFurnishing.of(extras))
	built.emit()


## Lowers the trusses with their chain hoists: [param share] 0 = up, 1 = all the way down.
func lower_trusses(share: float) -> void:
	for t: Dictionary in trusses.values():
		(t["knoten"] as Node3D).position.y = -float(t["hub"]) * clampf(share, 0.0, 1.0)


## [param p] (world) in the hall's space; the hall is a direct child of the scene.
func local(p: Vector3) -> Vector3:
	return transform.affine_inverse() * p


## Whether the player at [param p] (world) walks on the floors of the hall and its lot.
func holds(p: Vector3) -> bool:
	if not is_built():
		return false
	var at := local(p)
	return Arena.LOT.grow(-RIM).has_point(Vector2(at.x, at.z)) and absf(at.y) < ROOF_Y


## The hall of [param list] that [method holds] [param p]; null without one.
static func at(list: Array[ArenaHall], p: Vector3) -> ArenaHall:
	for hall: ArenaHall in list:
		if hall.holds(p):
			return hall
	return null


## Floor of the hall below [param p] (world), searched from its height; NAN if there is none.
func floor_under(p: Vector3) -> float:
	var y: Variant = InteriorBody.floor_at(get_world_3d().direct_space_state, p, p.y)
	return NAN if y == null else float(y)


## Whether [param p] (world) is under the roof of hall or foyer.
func is_inside(p: Vector3) -> bool:
	var at := local(p)
	return HOUSE.has_point(Vector2(at.x, at.z)) and absf(at.y) < ROOF_Y


## Shows the sections that can be seen from [param eye] (in the hall's space).
func show_for(eye: Vector3) -> void:
	var at := Vector2(eye.x, eye.z)
	var gap := distance_to(HULL, eye)
	var house := HOUSE.has_point(at) and eye.y < ROOF_Y
	var front := distance_to(Rect2(HOUSE.position, Vector2(HOUSE.size.x, 20.0)), eye)
	var back := at.y > BACK_Z
	var close := _within("huelle", gap, FAR_M)
	_show("huelle", close)
	_show("bogen", close)
	_show("huelle" + FAR, not close)
	_show("bogen" + FAR, not close)
	_show("vorplatz", _within("vorplatz", gap, YARD_M))
	var foyer := _within("foyer", front, FOYER_M)
	_show("foyer", foyer)
	_show("foyer_glas", foyer)
	_show("moebel", house or foyer)
	_show("sitze", house or foyer)
	_show("umgang", house or _within("umgang", front, RING_M))
	for part: String in ["saal", "rang", "vip"]:
		_show(part, house)
	_show("backstage", house or back and gap < RING_M)
	_show("led_rahmen", close)
	_show("schilder", close)
	_show("lieferhof", close)
	_show("led_innen", house)
	_show("led_platz", _within("led_platz", gap, PLACE_WALLS_M))


## Distance of [param eye] from the box over [param rect] up to the roof (m), 0 inside.
static func distance_to(rect: Rect2, eye: Vector3) -> float:
	var nearest := Vector3(
		clampf(eye.x, rect.position.x, rect.end.x),
		clampf(eye.y, 0.0, ROOF_Y),
		clampf(eye.z, rect.position.y, rect.end.y)
	)
	return eye.distance_to(nearest)


## Seats from the root extra [param raw], in Godot axes.
static func read_seats(raw: Variant) -> PackedVector4Array:
	var out := PackedVector4Array()
	for s: Dictionary in _list(raw):
		var at := Vector3(float(s["x"]), float(s["z"]) - SEAT_Y, -float(s["y"]))
		if str(s.get("art", "sitz")) == "sitz" and STANDS.has_point(Vector2(at.x, at.z)):
			out.append(Vector4(at.x, at.y, at.z, float(s.get("grad", 0.0))))
	return out


static func _list(raw: Variant) -> Array:
	var data: Variant = JSON.parse_string(raw) if raw is String and not raw.is_empty() else raw
	return data as Array if data is Array else []


func _sort_in(mesh: MeshInstance3D, motifs: Dictionary) -> void:
	var label := String(mesh.name)
	if motifs.has(label):
		var outside := label.begins_with("led_aussen") or label.begins_with("led_platz")
		var bright := OUTSIDE_BRIGHT if outside else INSIDE_BRIGHT
		walls.append(BandWall.of(mesh, motifs[label], bright))
		if label.begins_with("led_platz"):
			_add_to("led_platz", mesh)
		elif not outside:
			_add_to("led_innen", mesh)
	elif label.begins_with(PREFIX):
		var section := label.trim_prefix(PREFIX)
		section = PARTS_OF.get(section.get_slice("_", 0), section)
		_add_to(section, mesh)
		if section in INDOORS:
			InteriorLook.apply(mesh)
			ArenaFinish.calm_walls(mesh)


func _add_to(section: String, mesh: Node3D) -> void:
	if not sections.has(section):
		sections[section] = []
	sections[section].append(mesh)


## Near enough for [param section], with some slack once it is shown.
func _within(section: String, gap: float, limit: float) -> bool:
	return gap < limit + (SLACK_M if _shown.get(section, false) else -SLACK_M)


func _show(section: String, on: bool) -> void:
	if _shown.get(section) == on:
		return
	_shown[section] = on
	for mesh: Node3D in sections.get(section, []):
		mesh.visible = on


## Seats and furniture from the list; what is near stands first ([HouseFurniture]).
func _furnish(list: ArenaFurnishing) -> void:
	var stands := ArenaSeats.create(list.seats)
	add_child(stands)
	_add_to("sitze", stands)
	_add_to("vorplatz", _hang("Einlass", list.forecourt))
	for area: String in list.house:
		var section := "backstage" if area == ArenaFurnishing.BACKSTAGE else "moebel"
		_add_to(section, _hang("Einrichtung_" + area, list.house[area]))
	for row: String in list.trusses:
		var truss := _hang("Traverse_" + row, list.trusses[row]["teile"])
		_add_to("moebel", truss)
		trusses[row] = {"hub": list.trusses[row]["hub"], "knoten": truss}


func _hang(label: String, groups: Array[Dictionary]) -> Node3D:
	var node := Node3D.new()
	node.name = label
	add_child(node)
	var lamps := []
	for lamp: Node in get_children():
		if lamp is OmniLight3D:
			lamps.append({"pos": (lamp as OmniLight3D).position})
	HouseFurniture.hang(groups, node, lamps)
	return node


## A real light from the list `licht_json` of the model (Blender axes).
func _lamp(l: Dictionary) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(float(l["x"]), float(l["z"]), -float(l["y"]))
	lamp.omni_range = float(l["reichweite_m"])
	lamp.light_energy = LAMP_ENERGY * pow(lamp.omni_range / LAMP_REACH, 2.0)
	lamp.light_color = Color.html(str(l["farbe"]))
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = LAMP_FADE_M
	lamp.distance_fade_length = 20.0
	add_child(lamp)
	return lamp
