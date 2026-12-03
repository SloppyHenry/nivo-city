extends SceneTree
## GI.4: schlägt Türen für `resources/interiors/innenraeume.json` vor.
## Aufruf: godot --headless --path . -s res://tools/dev/innenraum_tueren.gd -- innen/gastro/pommesbude …
## Gibt je Modell die gefundenen Öffnungen der Außenhülle als JSON aus.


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
