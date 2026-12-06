extends SceneTree
## Suggests doors for `resources/interiors/innenraeume.json`.
## Call: godot --headless --path . -s res://tools/dev/innenraum/innenraum_tueren.gd -- <room> …
## Prints the openings of the outer shell found per model as JSON.


func _init() -> void:
	var keys := OS.get_cmdline_user_args()
	if keys.is_empty():
		keys = PackedStringArray(
			["innen/gastro/pommesbude", "innen/justiz/polizeiwache", "hochhaeuser/mt_wohn"]
		)
	for key: String in keys:
		var scene := load("res://assets/models/%s.glb" % key) as PackedScene
		if scene == null:
			print("fehlt: ", key)
			continue
		var root := scene.instantiate()
		var found := DoorFinder.find(InteriorMesh.part(root, InteriorMesh.AUSSEN))
		print(key, " ", JSON.stringify(found))
		root.free()
	quit()
