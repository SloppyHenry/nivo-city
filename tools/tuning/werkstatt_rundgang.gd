extends Node
## The tour of [code]werkstatt_vorschau.gd[/code]: opens the workshop, walks through a few choices
## and saves a picture of each; with `autos` every car for sale with a build of its own instead.

## Frames per picture, and the seconds the camera and the boot lid get at once in the second one
## (a window on a screen that is off draws only one frame per second).
const SETTLE := 4
const JUMP_S := 5.0
const PAINT: Array[String] = ["#22c7e8", "#ff2fd0", "#ffb43a", "#f2efe6", "#7a3cff", "#3fbf6a"]
const SLOTS: Array[String] = [
	"spoiler",
	"bumper_vorn",
	"bumper_hinten",
	"schweller",
	"kotfluegel",
	"haube",
	"dachhutze",
	"ruecklicht",
	"felge"
]

var _ui: WorkshopUi
var _out := "user://werkstatt_vorschau"
var _frame := 0
## Pictures of the car alone, without the screen around it.
var _bare := false
## [action, picture name] in order.
var _steps: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var root := get_tree().root
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(640, 360)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = WorkshopUi.new()
	layer.add_child(_ui)
	_open({"lack": "#e23b4f", "kennzeichen": "NEO 42"})
	if args.size() > 1 and args[1] == "autos":
		_all_cars()
	elif args.size() > 1 and args[1] == "lack":
		_paints()
	elif args.size() > 1 and args[1] == "felgen":
		_bare = true
		_rims()
	elif args.size() > 1 and args[1] == "musik":
		_bare = true
		_stereos()
	elif args.size() > 1 and args[1] == "lagen":
		_bare = true
		_layers()
	elif args.size() > 1 and args[1] == "vinyl":
		_vinyls()
	else:
		_walk()


func _open(plan: Dictionary) -> void:
	_ui.open(plan, {"car_roadster": {"lack": "#7cff4f"}}, Color.RED, 48500)


func _walk() -> void:
	_steps = [
		[func() -> void: pass, "01_auto"],
		[func() -> void: _ui.step_carousel(1), "02_garage"],
		[func() -> void: _ui.step_carousel(6), "03_kaufen"],
		[_open_group.bind(3), "04_gruppen"],
	]
	for shot: Array in [
		[2, "felge", 4],
		[2, "zoll", 5],
		[3, "spoiler", 3],
		[3, "bumper_vorn", 2],
		[3, "bumper_hinten", 2],
		[3, "kotfluegel", 3],
		[3, "haube", 1],
		[3, "dachhutze", 2],
		[3, "kofferraum", 3],
		[4, "ruecklicht", 1],
		[4, "unterboden", 1],
	]:
		var name := "%02d_%s_%d" % [_steps.size() + 1, shot[1], shot[2]]
		_steps.append([_choose.bind(shot[0], shot[1], shot[2]), name])


func _open_group(group: int) -> void:
	_open({"lack": "#e23b4f", "kennzeichen": "NEO 42"})
	_ui.enter()
	_ui.step_carousel(group)


func _choose(group: int, field: String, choice: int) -> void:
	_open_group(group)
	_ui.enter()
	_ui.step_carousel(WorkshopCatalog.subs_of(group, VehicleModels.PLAYER_TYPE).find(field))
	_ui.pick(choice)


## One car in every finish, then the bars for a free colour.
func _paints() -> void:
	for i: int in WorkshopCatalog.FINISH.size():
		var plan := {"lack": "#3a5cff", "finish": i, "felge": "nc_felge_y_bronze"}
		_steps.append([_open.bind(plan), "lack_%d" % i])
	_steps.append([_choose.bind(0, "lack", WorkshopCatalog.PAINT.size()), "lack_frei"])


## Every new rim in chrome, one in all versions, and the sizes on the car with the most room.
func _rims() -> void:
	var car := {"modell": "car_ev_crossover", "lack": "#3a5cff", "finish": 4, "zoll": 6}
	for part: Dictionary in TuningRules.parts():
		var id := str(part["id"])
		if id.begins_with("nc_felge_"):
			var plan := car.merged({"felge": id, "felge_art": CarRims.CHROME})
			_steps.append([_show_wheel.bind(plan), id])
	for kind: int in WorkshopCatalog.RIM_KINDS.size():
		var look := {"felge": "nc_felge_stern", "felge_art": kind, "felge_farbe": "#d6a648"}
		look["felge_farbe2"] = "#22e7ff"
		_steps.append([_show_wheel.bind(car.merged(look)), "art_%d" % kind])
	for step: int in [1, 5, 8]:
		var big := {"modell": "util_pickup_truck", "felge": "nc_felge_drift", "zoll": step}
		_steps.append([_show_wheel.bind(car.merged(big, true)), "zoll_%d" % step])


func _show_wheel(plan: Dictionary) -> void:
	_open(plan)
	_ui.stage._goal = [Vector3(3.1, 0.75, 2.7), Vector3(0.9, 0.42, 1.45)]


## The three stereos in the open boot of an estate, and the biggest one in the pick-up.
func _stereos() -> void:
	for size: int in [1, 2, 3, 4]:
		var plan := {"modell": "car_station_wagon", "lack": "#7a3cff", "finish": 4}
		plan["unterboden"] = "#22e7ff"
		plan["kofferraum"] = "nc_koffer_anlage_%d" % mini(size, 3)
		if size == 4:
			plan["modell"] = "util_pickup_truck"
		_steps.append([_show_boot.bind(plan), "anlage_%d" % size])


func _show_boot(plan: Dictionary) -> void:
	_open(plan)
	_ui.stage.focus(WorkshopCatalog.View.KOFFER)


## A short, a normal and a tall car with layers, from the right, the front, the left and above.
func _layers() -> void:
	var cars := {
		"car_micro_city":
		[
			{"motiv": "rennfeld"},
			{"motiv": "startnummer"},
			{"motiv": "schrift_turbotoast", "farben": ["#ffe14a", "#ff2fd0"]}
		],
		"car_ev_sedan":
		[{"motiv": "rauten", "farben": ["#2a1450", "#3e2070"]}, {"motiv": "drache"}],
		"car_retro_bulli":
		[
			{"motiv": "streifen_retro"},
			{"motiv": "kirschbluete"},
			{"motiv": "schrift_vollmond", "farben": ["#7a3cff", "#ff2fd0"]}
		],
	}
	var paint := {"car_micro_city": "#1e90a7", "car_ev_sedan": "#111116"}
	for typ: String in cars:
		var plan := {"modell": typ, "finish": 4, "lagen": cars[typ]}
		plan["lack"] = paint.get(typ, "#f2efe6")
		_steps.append([_view_from.bind(plan, Vector3(1.0, 0.12, 0.0)), typ + "_1"])
		_steps.append([_view_from.bind(plan, Vector3(0.45, 0.3, 0.8)), typ + "_2"])
		_steps.append([_view_from.bind(plan, Vector3(-1.0, 0.12, 0.0)), typ + "_3"])
		_steps.append([_view_from.bind(plan, Vector3(0.05, 0.9, 0.45)), typ + "_4"])


func _view_from(plan: Dictionary, side: Vector3) -> void:
	_open(plan)
	var aim := Vector3(0.0, 0.75, 0.0)
	_ui.stage._goal = [aim + side.normalized() * 7.6, aim]


## The pages of the vinyl list, then a colour of a layer.
func _vinyls() -> void:
	var layers := [
		{"motiv": "rauten", "farben": ["#7a3cff", "#22e7ff"]},
		{"motiv": "drache"},
		{"motiv": "zahl_42"}
	]
	_steps.append([_open_vinyl.bind(layers, 0), "vinyl_1_unten"])
	for i: int in VinylList.groups().size():
		_steps.append([_ui.vinyls.turn.bind(1), "vinyl_gruppe_%02d" % i])
	_steps.append([_open_vinyl.bind(layers, 3), "vinyl_2_drache"])
	_steps.append([_open_vinyl.bind(layers, 5), "vinyl_3_farbe"])


func _open_vinyl(layers: Array, sub: int) -> void:
	_open({"lack": "#1a0b33", "finish": 4, "lagen": layers})
	_ui.enter()
	_ui.step_carousel(1)
	_ui.enter()
	_ui.step_carousel(sub)


## Every car for sale with parts picked by its place in the list, from front and back.
func _all_cars() -> void:
	var n := 0
	var motifs: Array = VinylList.data()["motive"].map(
		func(m: Dictionary) -> String: return m["id"]
	)
	for entry: Array in TuningRules.cars():
		var typ := StringName(str(entry[0]))
		var plan := {
			"modell": String(typ),
			"lack": PAINT[n % PAINT.size()],
			"zoll": 2 + n % 4,
			"hoehe": 3,
			"lagen": [{"motiv": motifs[n * 5 % motifs.size()]}]
		}
		for i: int in SLOTS.size():
			var ids := CarParts.parts_for(typ, [SLOTS[i]] as Array[String])
			if not ids.is_empty() and (SLOTS[i] != "dachhutze" or n % 3 == 0):
				plan[SLOTS[i]] = ids[(n * 3 + i) % ids.size()]
		_steps.append([_open.bind(plan), "%s_vorn" % typ])
		_steps.append([_ui.stage.focus.bind(WorkshopCatalog.View.HINTEN), "%s_hinten" % typ])
		n += 1


func _process(_delta: float) -> void:
	var step := _frame / SETTLE
	if step >= _steps.size():
		get_tree().quit()
		return
	if _frame % SETTLE == 0:
		(_steps[step][0] as Callable).call()
	elif _frame % SETTLE == 1:
		_ui.stage._process(JUMP_S)
	elif _frame % SETTLE == SETTLE - 1:
		var from: Viewport = _ui.stage if _bare else get_tree().root as Viewport
		var picture := from.get_texture().get_image()
		picture.save_png(_out.path_join(str(_steps[step][1]) + ".png"))
	_frame += 1
