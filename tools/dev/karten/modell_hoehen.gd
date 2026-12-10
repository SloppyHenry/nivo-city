extends SceneTree
## Writes the height of every building model (height of its bounding box, in m)
## to `native/rust/src/mobil/hoehen.json` for the 3D city map of NivOS
## (docs/concepts/PHASE4_MOBIL.md). Optional: models missing from it are measured when a map
## loads ([ModelHeights]); the table only saves that time for the built-in city:
## godot --headless --path . -s res://tools/dev/karten/modell_hoehen.gd

const OUT := "res://native/rust/src/mobil/hoehen.json"


func _initialize() -> void:
	await process_frame
	var plan := CityPlan.load_or_plan(CityBuildings.PLAN)
	var keys := {}
	for p: GlbPlacement in plan.placements:
		if p.footprint.size() >= 3:
			keys["%s/%s" % [p.group, p.model]] = true
	var out := {}
	for key: String in keys:
		var height := ModelHeights.measure(key)
		if not is_nan(height):
			out[key] = height
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true) + "\n")
	print("Höhen: %d Modelle" % out.size())
	quit()
