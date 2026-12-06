extends SceneTree
## Counts wrongly placed vehicle signals of the map (rules: [AmpelCheck]) and
## names one view each for `cam_driver.gd`.
## Call: godot --headless --path . -s res://tools/dev/karten/ampel_check.gd

const CHECK := "res://tests/helpers/ampel_check.gd"
const CITY := "res://tests/helpers/real_city.gd"


## Only in the first frame: then the autoloads the layout needs are up.
func _process(_delta: float) -> bool:
	var city: GDScript = load(CITY)
	var check: GDScript = load(CHECK)
	var graph: Variant = city.call("graph")
	var layout: Variant = city.call("layout")
	var counts := {}
	var wrong := 0
	for k: int in layout.vehicle_count():
		var found: PackedStringArray = check.call("faults", graph, layout, k)
		wrong += 0 if found.is_empty() else 1
		for f: String in found:
			counts[f] = int(counts.get(f, 0)) + 1
	print("Ampeln: %d, Kreuzungen: %d" % [layout.vehicle_count(), layout.intersection_count])
	print("falsch: %d %s" % [wrong, counts])
	var on_road: PackedInt32Array = check.call("masts_on_any_road", graph, layout)
	print("Mast auf irgendeiner Fahrbahn: %d %s" % [on_road.size(), on_road])
	var wanted := OS.get_cmdline_user_args()
	if wanted.is_empty():
		_print_junctions(graph, layout)
	for arg: String in wanted:
		_print_poses(graph, layout, arg.to_int())
	return true


## `cam_driver.gd` views of junction [k]: from above and the driver's view of
## its first and last signal (call with `-- 19 58`).
func _print_poses(graph: Variant, layout: Variant, k: int) -> void:
	var p: Vector3 = graph.nodes[layout.intersection_nodes[k]]
	var views: Array[String] = ["k%d_oben:0.3:1.35:55:%.0f:%.1f:%.0f" % [k, p.x, p.y, p.z]]
	var arms: Array[int] = []
	for j: int in layout.vehicle_count():
		if layout.vehicle_intersections[j] == k:
			arms.append(j)
	for j: int in [arms[0], arms[arms.size() - 1]]:
		var back: Vector3 = -layout.vehicle_dirs[j]
		var at: Vector3 = layout.vehicle_positions[j] + back.cross(Vector3.UP) * 1.8
		var name := "k%d_arm%d" % [k, arms.find(j)]
		var yaw := atan2(back.x, back.z) + 0.15
		views.append("%s:%.2f:0.12:15:%.1f:%.1f:%.1f" % [name, yaw, at.x, at.y + 3.5, at.z])
	print(" ".join(views))


## Nodes with position, arm count, angles and classes (for choosing the images).
func _print_junctions(graph: Variant, layout: Variant) -> void:
	for k: int in layout.intersection_count:
		var n: int = layout.intersection_nodes[k]
		var arms: Array[String] = []
		for j: int in layout.vehicle_count():
			if layout.vehicle_intersections[j] == k:
				var d: Vector3 = layout.vehicle_dirs[j]
				var cls: int = graph.edges[layout.vehicle_edges[j]].cls
				arms.append("%d°/c%d" % [roundi(rad_to_deg(atan2(d.x, d.z))), cls])
		var p: Vector3 = graph.nodes[n]
		print("K%d (%.0f, %.1f, %.0f) %s" % [k, p.x, p.y, p.z, " ".join(arms)])
