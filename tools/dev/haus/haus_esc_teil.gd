extends "res://tools/dev/spieler/spieler_lauf_teil.gd"
## Sequence for [code]haus_esc_lauf.gd[/code]: modes in the own home, opened with F, left with Esc.

var _world: Node


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("HAUS ESC ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_world = get_tree().current_scene
	var session := _world.get_node_or_null("GameSession")
	var playing := await _until(func() -> bool: return session.call(&"is_playing"), 30.0)
	_check(playing, "Spielsitzung im Spiel (Esc öffnet sonst die Pause)")
	await _wait(3.0)
	_interiors.enter_saved(ServerPlace.home_of(_client.state.player_id))
	var ok := await _until(
		func() -> bool:
			return (
				_interiors.home.is_inside()
				and not _interiors.home.busy
				and not _interiors.home.furnishing.piece_nodes.is_empty()
			),
		20.0
	)
	_check(ok, "in der eigenen Wohnung")
	if ok:
		await _wait(1.5)
		await _pets()
		await _seat()
		await _editor()
		await _mirror()
	print("HAUS ESC ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _pets() -> void:
	var corner := _world.get_node("Tierecke") as PetHome
	await _stand_before(corner.get("_basket") as Node3D)
	await _key(KEY_F)
	await _wait(0.5)
	_check(corner.panel.visible, "Tiere: F öffnet den Tierbildschirm")
	await _shot("1_tiere_offen")
	await _escape("Tiere", func() -> bool: return corner.panel.visible)


func _seat() -> void:
	var use := _interiors.get_node("MoebelNutzen") as HomeUse
	var seat: Node3D = null
	for prefix: String in ["sofa", "sessel", "stuhl", "bank", "hocker", "barhocker"]:
		seat = _piece(prefix) if seat == null else seat
	_check(seat != null, "Sitzgelegenheit in der Wohnung")
	if seat == null:
		return
	print("  Sitz: %s" % HomeUseLook.teil_of(seat))
	await _stand_before(seat)
	await _key(KEY_F)
	var sat := await _until(func() -> bool: return _modes.avatar.body.motion.is_sitting(), 4.0)
	_check(sat, "Sitz: sitzt")
	await _wait(2.5)
	await _escape("Sitz", func() -> bool: return not str(use.get("_seat_uid")).is_empty())


func _editor() -> void:
	var home := _interiors.home
	var trg := home.room().to_global(home.furnishing.trigger_local_pos(home.room()))
	var found := false
	for i: int in 24:
		var dir := Vector3(sin(i * TAU / 12.0), 0.0, cos(i * TAU / 12.0))
		var at := trg + dir * (1.2 if i < 12 else 1.8)
		_modes.avatar.global_position = Vector3(at.x, _modes.avatar.global_position.y, at.z)
		_aim_at(Vector2(trg.x, trg.z))
		await _wait(0.15)
		if home.at_editor_trigger(_modes.avatar.position, _modes.avatar.yaw):
			found = true
			break
	_check(found, "Einrichten: Platz vor dem Auslöser gefunden")
	var use := _interiors.get_node("MoebelNutzen") as HomeUse
	var pets := _world.get_node("Tierecke") as PetHome
	print(
		"  vor F: Möbelziel %s, Tierziel %s" % [use.target.get("teil", ""), pets.call(&"_target")]
	)
	await _key(KEY_F)
	await _wait(1.0)
	_check(_interiors.editor.active, "Einrichten: F öffnet den Editor")
	if pets.panel.visible:
		print("  F ging an den Tierbildschirm")
		pets.panel.close()
	if not _interiors.editor.active:
		return
	await _key(KEY_H)
	await _wait(0.5)
	var photo: Object = _interiors.editor.ctx.dock.photo
	_check(photo != null and bool(photo.get("active")), "Foto: H öffnet den Fotomodus")
	await _escape("Foto", func() -> bool: return photo != null and bool(photo.get("active")))
	_check(_interiors.editor.active, "Foto: Editor bleibt nach Esc offen")
	await _escape("Einrichten", func() -> bool: return _interiors.editor.active)


func _mirror() -> void:
	var mirrors := get_tree().get_nodes_in_group(HomeMirror.GROUP)
	if mirrors.is_empty():
		print("  (kein Spiegel in der Wohnung)")
		return
	var m := mirrors[0] as Node3D
	var at := m.global_position + m.global_basis.z * 0.8
	_modes.avatar.global_position = Vector3(at.x, _modes.avatar.global_position.y, at.z)
	_aim_at(Vector2(m.global_position.x, m.global_position.z))
	await _wait(0.8)
	print(
		"  Spiegel nah: %s" % (HomeMirror.near(get_tree(), _modes.avatar.global_position) != null)
	)
	await _key(KEY_F)
	await _wait(1.5)
	_check(_interiors.look_open, "Spiegel: F öffnet das Aussehen")
	if _interiors.look_open:
		await _escape("Spiegel", func() -> bool: return _interiors.look_open)


## Presses the real Esc: [param still_open] must turn false, the pause menu stays shut and the
## world stays loaded. Closes a pause menu that opened anyway, so the run goes on.
func _escape(what: String, still_open: Callable) -> void:
	await _key(KEY_ESCAPE)
	await _wait(0.6)
	if get_tree().current_scene != _world:
		_check(false, "%s: Esc verlässt die Welt zum Hauptmenü" % what)
		print("HAUS ESC ERGEBNIS FEHLER (%d)" % _fails)
		get_tree().quit()
		return
	var session := _world.get_node_or_null("GameSession")
	var paused := session != null and session.get("_menu") != null
	_check(not still_open.call(), "%s: Esc verlässt den Modus" % what)
	_check(not paused, "%s: kein Pausenmenü beim selben Esc" % what)
	await _shot("esc_" + what.to_lower())
	if paused:
		session.call(&"close_pause")
		await _wait(0.5)
