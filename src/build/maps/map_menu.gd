class_name MapMenu
extends MapMenuPanel
## Map menu actions: load, new, save, rename, delete
## and confirmations in the panel. All input goes through fixed-name child elements.

signal load_requested(id: String)
signal autosave_requested(id: String)
signal autosave_now
signal closed

var _new: MapNewDialog
var _load: MapLoadDialog
var _confirm: String = ""
var _action_id: String = ""


func _ready() -> void:
	super._ready()
	_connect(&"BtnLaden", _on_load)
	_connect(&"BtnNeu", _on_new)
	_connect(&"BtnSpeichern", _on_save)
	_connect(&"BtnSaveAs", _on_save_as)
	_connect(&"BtnUmbenennen", _on_rename)
	_connect(&"BtnLoeschen", _on_delete)
	_connect(&"BtnAutosave", _on_autosave)
	_connect(&"BtnExport", _on_export)
	_connect(&"BtnSchliessen", closed.emit)
	_yes.pressed.connect(_on_yes)
	_no.pressed.connect(_on_no)
	_new = MapNewDialog.new()
	add_child(_new)
	_new.created.connect(_on_created)
	_new.visibility_changed.connect(_cover)
	_load = MapLoadDialog.new()
	add_child(_load)
	_load.chosen.connect(_on_load_chosen)
	_load.cancelled.connect(func() -> void: _hint.text = "Abgebrochen.")
	_load.visibility_changed.connect(_cover)


## The "Neue Karte" and load dialogs cover the whole menu; the list behind stays out of sight.
func _cover() -> void:
	var covered := _new.visible or (_load != null and _load.visible)
	var content := get_node_or_null(^"Inhalt") as Control
	if content != null:
		content.visible = not covered
	if not covered and visible:
		_focus.call_deferred()


func _connect(node_name: StringName, cb: Callable) -> void:
	var b: Button = _buttons.get(str(node_name)) as Button
	if b != null:
		b.pressed.connect(cb)


## Opens the menu and resets confirmations.
func open() -> void:
	_clear_confirm()
	_new.visible = false
	_load.visible = false
	super.open()
	_focus.call_deferred()


func _focus() -> void:
	BuildPad.focus_first(self)


func _ask(action: String, id: String, question: String, input: String = "") -> void:
	_confirm = action
	_action_id = id
	_input.visible = not input.is_empty()
	_input.text = input
	_hint.text = question
	_confirm_visible(true)
	if not input.is_empty():
		_input.grab_focus()


func _clear_confirm() -> void:
	_confirm = ""
	_action_id = ""
	_input.visible = false
	_input.text = ""
	_confirm_visible(false)


func _on_yes() -> void:
	var action := _confirm
	var id := _action_id
	var text := _input.text.strip_edges()
	if action == &"loeschen":
		var ok := MapLibrary.delete_map(id)
		if ok and session != null:
			session.forget(id)
		_hint.text = "Karte gelöscht." if ok else "Löschen fehlgeschlagen."
		_clear_confirm()
		refresh()
		return
	if action == &"umbenennen" and not text.is_empty():
		_hint.text = (
			"Umbenannt."
			if MapLibrary.rename(id, text) and _rename_session(id, text)
			else "Umbenennen fehlgeschlagen."
		)
	elif action == &"save_as" and not text.is_empty() and session != null:
		var new_id := session.save_as(text)
		_hint.text = "Gespeichert als %s." % text if not new_id.is_empty() else "Fehlgeschlagen."
	_clear_confirm()
	if action != &"loeschen":
		refresh()


func _rename_session(id: String, text: String) -> bool:
	if session != null and session.map_id == id:
		session.map.map_name = text
		return true
	return true


func _on_no() -> void:
	_clear_confirm()
	_hint.text = "Abgebrochen."


func _on_load() -> void:
	var e := _selected()
	if e.is_empty() or not bool(e["ok"]):
		return
	var id := str(e["id"])
	if session == null or id == session.map_id:
		return
	_open_map(&"laden", id)


func _on_autosave() -> void:
	var e := _selected()
	if not e.is_empty():
		_open_map(&"autosave", str(e["id"]))


## Loads map [param id] ([param action] "laden" or "autosave"); asks only about unsaved changes.
func _open_map(action: StringName, id: String) -> void:
	_clear_confirm()
	_confirm = action
	_action_id = id
	if session != null and session.dirty:
		_load.open(session.display_name(), not session.map_id.is_empty())
	else:
		_load_now()


func _on_load_chosen(save: bool) -> void:
	if save and not session.save():
		_hint.text = "Speichern fehlgeschlagen, nichts geladen."
		return
	if not save:
		autosave_now.emit()  # the discarded state stays available as autosave
	_load_now()


func _load_now() -> void:
	var action := _confirm
	var id := _action_id
	_clear_confirm()
	if action == &"autosave":
		autosave_requested.emit(id)
	else:
		load_requested.emit(id)


## Writes the map as `.npkarte` for the server admin service; the path is shown in the hint.
func _on_export() -> void:
	var e := _selected()
	if e.is_empty() or str(e["id"]).is_empty():
		_hint.text = "Bitte eine eigene, gespeicherte Karte wählen."
		return
	var path := MapBundle.export(_dir(e), str(e["id"]))
	if path.is_empty():
		_hint.text = "Export fehlgeschlagen."
		return
	_hint.text = (
		"Exportiert nach %s (in der Server-Verwaltung unter Karten hochladen)."
		% (ProjectSettings.globalize_path(path))
	)


func _on_new() -> void:
	_new.open()


func _on_created(kind: StringName, size_km: int, seed: int, display_name: String) -> void:
	if session == null:
		return
	if session.dirty:
		autosave_now.emit()
	var id := session.new_map(kind, size_km, seed, display_name)
	if id.is_empty():
		_new.show_error(
			"Die Karte konnte nicht gespeichert werden: %s" % "; ".join(session.last_errors)
		)
		return
	_new.visible = false
	closed.emit()


func _on_save() -> void:
	if session == null:
		return
	_hint.text = "Gespeichert." if session.save() else "Speichern fehlgeschlagen."
	refresh()


func _on_save_as() -> void:
	var e := _selected()
	if not e.is_empty():
		_ask(&"save_as", str(e["id"]), "Neuer Name:", str(e["name"]))


## Called from the street bar when no map folder has been saved yet.
func ask_save_as() -> void:
	open()
	_ask(&"save_as", "", "Name für diese Karte:", session.display_name())


func _on_rename() -> void:
	var e := _selected()
	if not e.is_empty():
		_ask(&"umbenennen", str(e["id"]), "Neuer Anzeigename:", str(e["name"]))


func _on_delete() -> void:
	var e := _selected()
	if not e.is_empty():
		_ask(&"loeschen", str(e["id"]), "Wirklich löschen?")
