extends SceneTree
func _init() -> void:
	var g := ParkedSpotFilter.grid(PackedVector2Array([Vector2(10.0, 1.0), Vector2(30.0, 0.0)]))
	var a := ParkedSpotFilter.free(g, Vector3(10.0, 0.0, 0.0), 0.0)
	var b := ParkedSpotFilter.free(g, Vector3(20.0, 0.0, 0.0), 0.0)
	var c := ParkedSpotFilter.free(g, Vector3(10.0, 0.0, 0.0), PI / 2.0)
	print("PF ", a, " ", b, " ", c)
	quit(0 if (not a and b and not c) else 1)
