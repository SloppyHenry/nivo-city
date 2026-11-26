class_name GreeneryEditorCore
extends Node3D
## Kern des Bepflanzungs-Editors.

const PLAN := "res://resources/city/street_plan.json"

var _streets: StreetBuilder
var _cam: EditorCamera
var _hud: GreeneryHud
var _saved_view: GreeneryView
var _draft_view: GreeneryView
var _mask: GreeneryMask
var _store: GreeneryStore
var _ghost: MeshInstance3D
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D
var _draw_line: MeshInstance3D
var _mouse := Vector2.ZERO
var _keys: Array[String] = []
var _ghost_key := ""
var _ghost_rot := 0.0
var _ghost_scale := 1.0
var _place_rng := RandomNumberGenerator.new()
var _tool := "set"
var _drawing := false
var _draw_shape := "polygon"
var _draw_points: PackedVector2Array = PackedVector2Array()
var _draft_area: Variant = null
var _draft_objects: Array[Dictionary] = []
var _preset := "park"


func _setup_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT_SKY
	env.environment.ambient_light_energy = 1.5
	env.environment.glow_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_color = NeonPalette.MOON
	add_child(sun)
	_cam = EditorCamera.new()
	add_child(_cam)
	_cam.current = true


func _setup_streets() -> void:
	_streets = StreetBuilder.new()
	_streets.name = "Streets"
	add_child(_streets)
	var buildings: Array[GlbPlacement] = CityBuildings.plan_all(PLAN)
	_mask = GreeneryPlacements.mask_for(_streets.graph, buildings)
	_mask.add_plan_paths(_streets.plan)
	var lots: Array[Dictionary] = []
	for b: GlbPlacement in buildings:
		var pts: Array = []
		for v: Vector2 in b.footprint:
			pts.append([v.x, v.y])
		lots.append({"shape": "polygon", "points": pts})
	var lot_view := GreeneryView.new()
	lot_view.name = "Gebaeudeumrisse"
	add_child(lot_view)
	lot_view.show_outlines(lots, NeonPalette.NEON_VIOLET)


func _setup_ghost() -> void:
	_ok_mat = _ghost_mat(NeonPalette.NEON_GREEN)
	_bad_mat = _ghost_mat(NeonPalette.SIGNAL_RED)
	_ghost = MeshInstance3D.new()
	_ghost.visible = false
	add_child(_ghost)


func _ghost_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _setup_draw_line() -> void:
	_draw_line = MeshInstance3D.new()
	_draw_line.visible = false
	add_child(_draw_line)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = GreeneryHud.new()
	layer.add_child(_hud)
	_hud.tool_changed.connect(_on_tool_changed)
	_hud.undo_pressed.connect(_undo)
	_hud.back_pressed.connect(_back)
	_hud.catalog.selection_changed.connect(_on_selection)


func _refresh_saved() -> void:
	var objs: Array[Dictionary] = []
	for area: Dictionary in _store.areas:
		objs.append_array(GreeneryGenerator.generate(area, _mask, GreeneryPlacements.MARGIN))
	for obj: Dictionary in _store.objects:
		objs.append(obj)
	_saved_view.show_objects(objs)
	_saved_view.show_ground(_store.areas)
	_saved_view.show_outlines(_store.areas, NeonPalette.NEON_PINK)


func _new_ghost_values() -> void:
	_ghost_rot = _place_rng.randf_range(0.0, 360.0)
	_ghost_scale = 1.0 + _place_rng.randf_range(-0.15, 0.15)


func _changed(msg: String) -> void:
	var ok := _store.save_to(GreeneryData.path_for(PLAN))
	_refresh_saved()
	_update_draft()
	_hud.set_status(msg + (" · gespeichert" if ok else " · SPEICHERN FEHLGESCHLAGEN"))
	_update_ghost()


func _back() -> void:
	if not SceneRouter.is_busy():
		SceneRouter.go_to(SceneRouter.MAIN_MENU)


func _undo() -> void:
	if _store.undo():
		_changed("Rückgängig")


func _update_draft() -> void:
	pass


func _on_tool_changed(_tool_name: String) -> void:
	pass


func _on_selection(_keys_in: Array[String]) -> void:
	pass


func _update_ghost() -> void:
	pass
