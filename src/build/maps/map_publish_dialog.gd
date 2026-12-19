class_name MapPublishDialog
extends PanelContainer
## "Veröffentlichen …" in the "Karte" menu: shows the check result (errors block, with a jump to
## the findings list), bundle size and needed features, picks one of "Meine Server", logs in at
## its admin service and uploads the map ([MapPublishLink]); afterwards optionally "Als aktive
## Karte setzen". Without a reachable service the file export stays. Buttons only (pad: D-pad, A).

signal closed

const FONT_SIZE := 8
const FIELD_WIDTH := 150.0

## Opens the check panel (findings list) of the editor.
var show_findings: Callable = Callable()
var link := MapPublishLink.new()
var prep: Dictionary = {}
var targets: Array[Dictionary] = []
var target := 0
## Last answer text (tests, window checks).
var result := ""

var _dir := ""
var _id := ""
var _status: Label
var _info: Label
var _target: Label
var _url: LineEdit
var _admin: LineEdit
var _password: LineEdit
var _code: LineEdit
var _result: Label
var _send: Button
var _activate: Button
var _findings: Button


func _ready() -> void:
	name = "VeroeffentlichenDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(link)
	var box := MapDialogStyle.frame(self, &"globe", "Veröffentlichen")
	_status = _label(box, "Pruefung", "")
	_info = _label(box, "Buendel", "")
	_info.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	var row := _row(box, "ZeileServer", "Server")
	_button(row, "ServerZurueck", "◀", step_target.bind(-1))
	_target = _label(row, "ServerName", "")
	_target.custom_minimum_size.x = FIELD_WIDTH - 28.0
	_button(row, "ServerWeiter", "▶", step_target.bind(1))
	_url = _field(box, "Adresse", "Verwaltung", "http://…:24561")
	_admin = _field(box, "Verwalter", "Name", "Verwalter")
	_password = _field(box, "Passwort", "Passwort", "")
	_password.secret = true
	_code = _field(box, "Code", "Zweiter Faktor", "falls eingerichtet")
	_result = _label(box, "Ergebnis", "")
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.custom_minimum_size.x = 220.0
	var buttons := HBoxContainer.new()
	buttons.name = "BtnZeile"
	box.add_child(buttons)
	_findings = _button(buttons, "BtnFundliste", "Zur Fundliste", _on_findings)
	_send = _button(buttons, "BtnSenden", "Senden", send)
	_activate = _button(buttons, "BtnAktiv", "Als aktive Karte setzen", activate)
	_button(buttons, "BtnDatei", "Als Datei", export_file)
	_button(buttons, "BtnSchliessen", "Schließen", close)


## Opens for the saved map [param id] in [param dir] with the check [param findings].
func open(dir: String, id: String, findings: Array[Dictionary]) -> void:
	_dir = dir
	_id = id
	prep = MapPublish.prepare(dir, id, findings)
	targets = MapPublish.targets()
	target = 0
	result = ""
	_show_target()
	_refresh()
	show()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	BuildPad.focus_first.call_deferred(self)


func close() -> void:
	visible = false
	_password.text = ""
	closed.emit()


func step_target(by: int) -> void:
	if targets.is_empty():
		return
	target = (target + by + targets.size()) % targets.size()
	_show_target()


## Logs in and uploads; the answer shows as German text.
func send() -> void:
	if bool(prep.get("blocked", true)):
		return
	var url := _url.text.strip_edges()
	var why := MapPublish.url_problem(url)
	if not why.is_empty():
		_say(why)
		return
	_send.disabled = true
	_say("Anmelden …")
	link.base = url
	var a := MapPublish.answer(
		"anmelden",
		await link.login(_admin.text.strip_edges(), _password.text, _code.text.strip_edges())
	)
	_password.text = ""
	if not a["ok"]:
		_fail(str(a["text"]))
		return
	FernStore.remember_admin(str(targets[target]["id"]), url, _admin.text.strip_edges())
	_say("Hochladen …")
	var u := MapPublish.answer("hochladen", await link.upload(prep["bundle"] as Dictionary))
	_send.disabled = false
	if not u["ok"]:
		_fail(str(u["text"]))
		return
	_say(str(u["text"]))
	_activate.visible = true


## Sets the uploaded map as the server's active map.
func activate() -> void:
	_activate.disabled = true
	var r := MapPublish.answer("aktiv", await link.activate(_id))
	_activate.disabled = false
	_say(str(r["text"]))


## The file export stays as the way without a server.
func export_file() -> void:
	var path := MapBundle.export(_dir, _id)
	_say(
		(
			"Gespeichert: %s" % ProjectSettings.globalize_path(path)
			if not path.is_empty()
			else "Export fehlgeschlagen."
		)
	)


func _fail(text: String) -> void:
	_send.disabled = false
	var path := MapBundle.export(_dir, _id) if text.contains("antwortet nicht") else ""
	_say(
		(
			text
			+ (
				"\nDie Karte liegt als Datei bereit: %s" % ProjectSettings.globalize_path(path)
				if not path.is_empty()
				else ""
			)
		)
	)


func _say(text: String) -> void:
	result = text
	if _result != null:
		_result.text = text


func _on_findings() -> void:
	close()
	if show_findings.is_valid():
		show_findings.call()


func _show_target() -> void:
	if targets.is_empty() or _target == null:
		return
	var t := targets[target]
	_target.text = str(t["name"])
	_url.text = str(t["url"])
	_admin.text = str(t["admin"])


func _refresh() -> void:
	var blocked := bool(prep.get("blocked", true))
	_status.text = "Prüfung: gesperrt" if blocked else "Prüfung: in Ordnung"
	_status.add_theme_color_override(
		&"font_color", NeonPalette.SIGNAL_YELLOW if blocked else NeonPalette.NEON_GREEN
	)
	_info.text = str(prep.get("text", ""))
	_findings.visible = int(prep.get("errors", 0)) > 0
	_send.disabled = blocked
	_activate.visible = false
	_result.text = ""


func _row(box: VBoxContainer, node_name: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	box.add_child(row)
	_label(row, "Name", text).custom_minimum_size.x = 60.0
	return row


func _field(box: VBoxContainer, node_name: String, text: String, hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.name = node_name
	e.placeholder_text = hint
	e.custom_minimum_size.x = FIELD_WIDTH
	e.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_row(box, "Zeile" + node_name, text).add_child(e)
	return e


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	MapDialogStyle.button(b, node_name == "BtnSenden")
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## D-pad, A and B while open: exactly one focus step or press ([MapDialogPad]).
func _input(event: InputEvent) -> void:
	if MapDialogPad.handle(self, event, close):
		get_viewport().set_input_as_handled()
