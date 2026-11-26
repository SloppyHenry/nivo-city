class_name GreeneryEditor
extends GreeneryEditorTools
## Bepflanzungs-Editor (Hauptskript).


func _ready() -> void:
	_place_rng.randomize()
	_setup_world()
	_setup_streets()
	_store = GreeneryStore.new()
	_store.load_from(GreeneryData.path_for(PLAN))
	_saved_view = GreeneryView.new()
	add_child(_saved_view)
	_draft_view = GreeneryView.new()
	add_child(_draft_view)
	_setup_ghost()
	_setup_draw_line()
	_setup_hud()
	_hud.preset_changed.connect(_on_preset_changed)
	_hud.density_changed.connect(_on_density_changed)
	_hud.min_dist_changed.connect(_on_min_dist_changed)
	_hud.side_offset_changed.connect(_on_side_offset_changed)
	_hud.ground_changed.connect(_on_ground_changed)
	_hud.seed_changed.connect(_on_seed_changed)
	_hud.reroll_pressed.connect(_on_reroll)
	_hud.mix_pressed.connect(_on_mix)
	_hud.apply_pressed.connect(_apply_draft)
	_hud.discard_pressed.connect(_discard_draft)
	_refresh_saved()
	_new_ghost_values()
	_update_ghost()


func _update_draft() -> void:
	if _draft_area == null:
		_draft_view.clear()
		_hud.set_generator_visible(false)
		return
	_draft_objects = GreeneryGenerator.generate(_draft_area, _mask, GreeneryPlacements.MARGIN)
	_draft_view.show_objects(_draft_objects)
	_draft_view.show_ground([_draft_area as Dictionary])
	_draft_view.show_outlines([_draft_area as Dictionary], NeonPalette.NEON_CYAN)
	_hud.set_generator_visible(true)
	_hud.set_generator_values(_draft_area as Dictionary)
	_hud.set_generator_count(_draft_objects.size())


func _on_preset_changed(preset: String) -> void:
	if _draft_area == null:
		return
	_preset = preset
	var d := GreeneryGenerator.default_area(preset)
	var area: Dictionary = _draft_area
	area["preset"] = preset
	area["density"] = d["density"]
	area["min_dist"] = d["min_dist"]
	area["mix"] = (d["mix"] as Dictionary).duplicate(true)
	area["ground"] = d["ground"]
	_hud.set_generator_values(area)
	_update_draft()


func _on_density_changed(value: float) -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["density"] = value
	_update_draft()


func _on_min_dist_changed(value: float) -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["min_dist"] = value
	_update_draft()


func _on_side_offset_changed(value: float) -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["side_offset"] = value
	_update_draft()


func _on_ground_changed(ground: String) -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["ground"] = ground
	_update_draft()


func _on_seed_changed(value: int) -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["seed"] = value
	_update_draft()


func _on_reroll() -> void:
	if _draft_area == null:
		return
	(_draft_area as Dictionary)["seed"] = _place_rng.randi()
	_hud.set_generator_values(_draft_area as Dictionary)
	_update_draft()


func _on_mix() -> void:
	if _draft_area == null or _keys.is_empty():
		return
	var mix := {}
	for key: String in _keys:
		mix[key] = 1.0
	(_draft_area as Dictionary)["mix"] = mix
	_hud.set_generator_values(_draft_area as Dictionary)
	_update_draft()


func _apply_draft() -> void:
	if _draft_area == null:
		return
	_store.add_area(_draft_area as Dictionary)
	_draft_area = null
	_draft_objects.clear()
	_draft_view.clear()
	_hud.set_generator_visible(false)
	_changed("Fläche übernommen")


func _discard_draft() -> void:
	_draft_area = null
	_draft_objects.clear()
	_draft_view.clear()
	_hud.set_generator_visible(false)
	_hud.set_status("Entwurf verworfen")
