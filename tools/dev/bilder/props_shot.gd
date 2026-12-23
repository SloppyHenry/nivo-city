extends SceneTree
## Furniture and plants of the groups `props` and `pflanzen` where the planners put them in the
## real city, by day, by night and in snow. Needs a window. Writes
## `.tmp/shots/props_<time>_<model>.png`.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/dev/bilder/props_shot.gd
## Dynamically typed (autoloads).

const DIR := "res://.tmp/shots"
## Model -> [camera distance, look height] (m).
const MODELS: Dictionary = {
	"parkbank_klassisch_neon": [4.0, 0.5],
	"bushaltestelle_neon": [7.0, 1.4],
	"litfasssaeule_neon": [7.0, 1.5],
	"stromkasten_neon": [4.0, 0.7],
	"fahrradstaender_besetzt_neon": [4.5, 0.5],
	"e_ladesaeule_neon": [4.0, 0.9],
	"muelleimer_stadt_neon": [4.0, 0.6],
	"pavillon_neon": [10.0, 1.8],
	"springbrunnen_neon": [8.0, 1.0],
	"picknicktisch_neon": [5.0, 0.5],
	"parklaterne_neon": [7.0, 1.8],
	"felsengruppe": [5.0, 0.5],
	"busch_rund": [5.0, 0.5],
	"busch_blueten": [5.0, 0.5],
	"busch_rund_neon": [6.0, 0.5],
	"wildgras_hoch": [4.0, 0.5],
}
const WARM_SECONDS := 25.0

var _cam := Camera3D.new()
var _spots := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	change_scene_to_file("res://src/world/world.tscn")
	_run.call_deferred()


func _run() -> void:
	await create_timer(WARM_SECONDS).timeout
	var city: Node = current_scene.find_child("CityLife", true, false)
	city.add_child(_cam)
	_cam.fov = 55.0
	var hud: Node = current_scene.find_child("Hud", true, false)
	for c: Node in hud.get_children() if hud != null else []:
		if c is CanvasItem:
			(c as CanvasItem).visible = false
	_collect(root)
	for model: String in MODELS:
		print("PROPS %s: %d" % [model, (_spots.get(model, []) as Array).size()])
	await _series("tag", 13.0, "klar", "sommer")
	await _series("nacht", 23.2, "klar", "sommer")
	await _series("schnee", 13.0, "schnee", "winter")
	print("PROPS fertig")
	quit()


## Placements of every model: batches `Furn_<model>` on the streets, stacks `<group>_<model>_…`.
func _collect(node: Node) -> void:
	for model: String in MODELS:
		var name := str(node.name)
		var stack := RegEx.create_from_string("^(props|pflanzen)_%s_-?\\d+_-?\\d+$" % model)
		if name == "Furn_" + model or stack.search(name) != null:
			_read(node, model)
	for c: Node in node.get_children():
		_collect(c)


func _read(node: Node, model: String) -> void:
	var batches: Array = node.find_children("*", "MultiMeshInstance3D", true, false)
	if node is MultiMeshInstance3D:
		batches.append(node)
	for b: MultiMeshInstance3D in batches:
		if str(b.name).contains("chnee"):
			continue
		for i: int in b.multimesh.instance_count:
			var at := b.global_transform * b.multimesh.get_instance_transform(i)
			(_spots.get_or_add(model, []) as Array).append(at)


func _series(time: String, hour: float, weather: String, season: String) -> void:
	var clock: Object = current_scene.get_node("GameHost").call("server_core").get("clock")
	clock.set("seconds", fposmod(hour - 21.0, 24.0) * 60.0)
	var w: Dictionary = (clock.get("weather") as Dictionary).duplicate(true)
	w["jahreszeit"] = season
	w["manuell"] = {"lage": weather, "ab": 0.0, "bis": -1.0}
	clock.set("weather", w)
	await create_timer(12.0).timeout
	for model: String in MODELS:
		var list: Array = _spots.get(model, [])
		if list.is_empty():
			continue
		var at: Transform3D = list[list.size() / 2]
		var view: Array = MODELS[model]
		var side := (-at.basis.z).normalized().rotated(Vector3.UP, 0.5)
		var look := at.origin + Vector3.UP * float(view[1])
		_cam.look_at_from_position(look + side * float(view[0]) + Vector3.UP * 1.1, look)
		_cam.make_current()
		await create_timer(1.5).timeout
		root.get_texture().get_image().save_png("%s/props_%s_%s.png" % [DIR, time, model])
