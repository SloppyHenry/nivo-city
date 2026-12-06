extends "res://tests/test_case.gd"
## Tests for live reloading of the street editor.

const TMP := "user://live_reload_test.json"


func after_each() -> void:
	DirAccess.remove_absolute(TMP)


## Missing file = 0, existing file = modification time > 0.
func test_stamp_of() -> void:
	assert_eq(StreetLiveReload.stamp_of(TMP), 0, "fehlt")
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	assert_true(StreetLiveReload.stamp_of(TMP) > 0, "vorhanden")


## rebuild() replaces the meshes: same child count as after the first build.
func test_rebuild_replaces_children() -> void:
	var builder := StreetBuilder.new()
	builder.build()
	var first := builder.get_child_count()
	builder.rebuild()
	assert_eq(builder.get_child_count(), first, "keine doppelten Meshes")
	assert_true(builder.graph.edges.size() > 50, "Graph neu gebaut")
	builder.free()
