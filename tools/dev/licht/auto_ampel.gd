extends "res://tools/dev/licht/auto_licht_lauf.gd"
## Cars waiting at a light with a person between them ([code]auto_licht.gd -- --ampel[/code]), with
## the settings a player with a middling computer uses: full fog and glow, 720 lines.

const LOOKS: Array[String] = ["jetzt", "neu", "neu_fahrbahn"]
const COLORS: Array[Color] = [
	Color(0.75, 0.1, 0.08), Color(0.9, 0.65, 0.1), Color(0.1, 0.35, 0.8), Color(0.85, 0.85, 0.85)
]
const TYPES: Array[StringName] = [
	&"util_delivery_van", &"car_hatchback", &"car_ev_sedan", &"car_hatchback"
]
## Distance between two waiting cars (m).
const GAP := 7.4


func start(args: PackedStringArray = []) -> void:
	var g := Settings.data.graphics
	g.light_quality = SettingsOptions.Quality.HIGH
	g.volumetric_fog = true
	g.glow = 2.0
	g.fog = 0.3
	g.render_height = 720
	g.ssr = true
	g.ssao = true
	Settings.changed.emit(&"graphics")
	await super(args)


## End of the nearest lane with a light that is long enough for the queue, +z ahead.
func _lane() -> Transform3D:
	var net := _life.router.net
	var best := Transform3D.IDENTITY
	var least := INF
	for i: int in net.pieces.size():
		var piece := net.pieces[i]
		if piece.light < 0 or piece.length < 34.0:
			continue
		var stop := piece.length - 3.0
		var end := net.point_at(i, stop)
		var away := Vector2(end.x, end.z).distance_to(PLACE)
		if away < least:
			least = away
			var ahead := net.heading_at(i, stop)
			best = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.y)), end)
	return best


func _put_cars() -> void:
	for i: int in TYPES.size():
		_car("auto%d" % i, TYPES[i], _at(0.0, -GAP * i - 3.0), COLORS[i])
		var lights := _cars["auto%d" % i].get_node("Licht") as PlayerCarLights
		lights.set_braking(i != 1)


func _shoot(sky: String) -> void:
	var between := _stage.global_transform * Vector3(0.45, 0.0, -GAP * 0.5 - 3.3)
	_modes.put(Vector2(between.x, between.z), _stage.global_rotation.y + PI * 0.5, 1)
	_look(_views()["seite"])
	await _wait(4.0)
	await _no_flash()
	print("GEHWEG: Figur %s, gewollt %s" % [_modes.avatar.global_position, between])
	get_tree().paused = true
	for node: Node in _life.find_children("*", "VehicleLights", true, false):
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	StreetLight.use(true, get_tree())
	for look: String in LOOKS:
		CarLight.use(look != "jetzt", get_tree())
		RoadRelief.use(look == "neu_fahrbahn")
		await _wait(1.0)
		for view: String in _views():
			await _picture(_views()[view], "%s_%s_%s" % [view, sky, look])
	CarLight.use(false, get_tree())
	RoadRelief.use(false)
	get_tree().paused = false


func _views() -> Dictionary:
	var xf := _stage.global_transform
	return {
		"seite": [xf * Vector3(8.5, 1.9, -8.5), xf * Vector3(0.0, 0.7, -8.0)],
		"vorn": [xf * Vector3(3.2, 1.7, 5.0), xf * Vector3(-0.2, 0.6, -7.0)],
		"hinten": [xf * Vector3(2.6, 1.7, -32.0), xf * Vector3(0.0, 0.6, -20.0)],
		"boden": [xf * Vector3(3.4, 1.7, 1.0), xf * Vector3(0.4, 0.0, 5.5)],
	}


func _save(label: String) -> void:
	super("ampel_" + label)
