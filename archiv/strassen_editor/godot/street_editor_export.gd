extends SceneTree
## Export für den Straßeneditor (`docs/STRASSENEDITOR.md`): lädt den Plan,
## wendet `street_plan.overrides.json` an, baut Graph und Meshes, prüft alle
## Regeln und schreibt `tools/strassen_editor/data/netz.json`.
## Aufruf: godot --headless --path . -s tools/dev/street_editor_export.gd
## Optional: `-- out:<Pfad>` für eine andere Zieldatei, `-- ohne` = ohne Overrides
## (der generierte Plan, für die Vorher-Ansicht des Editors), `-- ops:<Pfad>` =
## andere Override-Datei (zum Nachspielen).

const PLAN := "res://resources/city/street_plan.json"
const OUT := "res://tools/strassen_editor/data/netz.json"


func _initialize() -> void:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(PLAN, ground, false)
	if plan == null:
		quit(1)
		return
	var overrides := _read_overrides()
	var log_lines := StreetOverrides.apply(plan, overrides, ground)
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var marks := StreetMarkings.build(graph, plan)
	var plazas := StreetPlazas.build(graph, plan)
	var report := StreetChecker.check_built(graph, meshes, marks, plazas)
	var doc := StreetEditorExport.to_dict(plan, graph, report, overrides, log_lines)
	var out := _out_path()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		push_error("Export: %s nicht schreibbar" % out)
		quit(1)
		return
	f.store_string(JSON.stringify(doc))
	f.close()
	print("Export: %s (%d Kanten, %d Verstöße)" % [out, graph.edges.size(), report.total()])
	for line: String in log_lines:
		print("  override ", line)
	quit(0)


func _read_overrides() -> Dictionary:
	if "ohne" in OS.get_cmdline_user_args():
		return {"version": 1, "ops": []}
	var path := StreetOverrides.path_for(PLAN)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("ops:"):
			path = arg.substr(4)
	if not FileAccess.file_exists(path):
		return {"version": 1, "ops": []}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return raw if raw is Dictionary else {"version": 1, "ops": []}


func _out_path() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out:"):
			return arg.substr(4)
	return ProjectSettings.globalize_path(OUT)
