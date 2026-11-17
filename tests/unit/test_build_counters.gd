extends "res://tests/test_case.gd"
## Tests für die Bau-Zähler (T0.3): build_usec_last/build_usec_max der Builder,
## die in _process arbeiten (TerrainStreamer, LandscapeStreamer, ZoneStreamer,
## QuarterBatchNode).

const TerrainStreamerScript := preload("res://src/world/terrain/terrain_streamer.gd")
const LandscapeStreamerScript := preload("res://src/world/region/landscape_streamer.gd")
const ZoneStreamerScript := preload("res://src/world/city/zone_streamer.gd")
const QuarterBatchScript := preload("res://src/world/voxel/quarter_batch.gd")


func test_counters_start_at_zero() -> void:
	for script: GDScript in _scripts():
		var node: Node = script.new()
		assert_eq(node.get("build_usec_last"), 0)
		assert_eq(node.get("build_usec_max"), 0)


func test_record_build_updates_last_and_max() -> void:
	for script: GDScript in _scripts():
		var node: Object = script.new()
		node.call("_record_build", 500)
		assert_eq(node.get("build_usec_last"), 500)
		assert_eq(node.get("build_usec_max"), 500)
		node.call("_record_build", 200)
		assert_eq(node.get("build_usec_last"), 200)
		assert_eq(node.get("build_usec_max"), 500)
		node.call("_record_build", 900)
		assert_eq(node.get("build_usec_last"), 900)
		assert_eq(node.get("build_usec_max"), 900)


func _scripts() -> Array[GDScript]:
	return [TerrainStreamerScript, LandscapeStreamerScript, ZoneStreamerScript, QuarterBatchScript]
