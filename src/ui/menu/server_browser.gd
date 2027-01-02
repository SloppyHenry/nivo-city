class_name ServerBrowser
extends MenuScreen
## "Find servers": fetches the public server list (setting `network.directory_url`),
## shows name, players/max, map, password and ping; a selection takes over the address.
## Below that, servers on the home network ([LanScan], mDNS), also without internet.

## The player has chosen [param address].
signal chosen(address: String)

const HINT := "↑↓ Auswahl · Enter übernehmen · Esc zurück"
const PAD_HINT := "Steuerkreuz Auswahl · A übernehmen · B zurück"
const NO_URL := "Keine Serverliste eingestellt. Adresse oben eintragen (http:// oder https://)."

var url_edit := LineEdit.new()
var status := Label.new()
var entries: Array[Dictionary] = []

var _http := HTTPRequest.new()
var _rows := VBoxContainer.new()
var _lan := LanScan.new()
var _lan_rows := VBoxContainer.new()
var _lan_ids: Array[String] = []
var _lan_timer := Timer.new()
var _with_lan := true


## [param with_lan] false: only the public list.
func _init(with_lan: bool = true) -> void:
	super._init("Server suchen", HINT, PAD_HINT)
	_with_lan = with_lan
	name = "ServerBrowser"
	limit_height(240.0)


func _ready() -> void:
	url_edit.text = Settings.data.network.directory_url
	url_edit.placeholder_text = "https://liste.example.org"
	url_edit.max_length = ServerDirectory.MAX_URL
	url_edit.text_submitted.connect(func(_t: String) -> void: refresh())
	PadKeyboard.attach(url_edit)
	list.add_child(url_edit)
	add_button("Aktualisieren", refresh)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 300.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	list.add_child(_rows)
	_http.timeout = 10.0
	_http.request_completed.connect(_on_completed)
	add_child(_http)
	refresh()
	if not _with_lan:
		return
	var lan_title := Label.new()
	lan_title.text = "Im Heimnetz"
	list.add_child(lan_title)
	list.add_child(_lan_rows)
	_start_lan()


## Fetch the list again; saves the list's address.
func refresh() -> void:
	var base := ServerDirectory.clean_url(url_edit.text)
	if base.is_empty():
		status.text = NO_URL
		url_edit.grab_focus()
		return
	Settings.data.network.directory_url = base
	Settings.commit(&"network")
	Settings.save()
	_http.cancel_request()
	status.text = "Lade Liste …"
	if _http.request(ServerDirectory.list_url(base)) != OK:
		status.text = "Die Liste ist nicht erreichbar."


func _on_completed(
	result: int, code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		status.text = "Die Liste ist nicht erreichbar (%d)." % code
		return
	show_entries(ServerDirectory.parse(body.get_string_from_utf8()))


## Shows [param list_entries] and measures each server's ping.
func show_entries(list_entries: Array[Dictionary]) -> void:
	entries = list_entries
	for c: Node in _rows.get_children():
		c.queue_free()
	status.text = "Keine öffentlichen Server online." if entries.is_empty() else ""
	for entry: Dictionary in entries:
		var b := Button.new()
		b.text = ServerDirectory.line(entry, -1)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if bool(entry.get("zu_neu", false)):
			b.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
		b.pressed.connect(func() -> void: chosen.emit(str(entry["adresse"])))
		_rows.add_child(b)
		_ping(entry, b)
	if not entries.is_empty():
		(_rows.get_child(0) as Button).grab_focus()


func _ping(entry: Dictionary, b: Button) -> void:
	var p := ServerPing.new()
	add_child(p)
	p.measured.connect(func(ms: int) -> void: b.text = ServerDirectory.line(entry, ms))
	p.failed.connect(func() -> void: b.text = ServerDirectory.line(entry, -1) + " (offline)")
	p.measured.connect(func(_ms: int) -> void: p.queue_free())
	p.failed.connect(p.queue_free)
	p.ping(str(entry["adresse"]))


func _start_lan() -> void:
	var problem := _lan.start()
	if not problem.is_empty():
		var l := Label.new()
		l.text = problem
		_lan_rows.add_child(l)
		return
	_lan_timer.wait_time = 1.0
	_lan_timer.timeout.connect(show_lan)
	add_child(_lan_timer)
	_lan_timer.start()


## Redraw the home network list when the servers found have changed.
func show_lan() -> void:
	var found := _lan.servers()
	var ids: Array[String] = []
	for entry: Dictionary in found:
		ids.append(str(entry["adresse"]))
	if ids == _lan_ids:
		return
	_lan_ids = ids
	for c: Node in _lan_rows.get_children():
		c.queue_free()
	for entry: Dictionary in found:
		var b := Button.new()
		b.text = LanScan.line(entry)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: chosen.emit(str(entry["adresse"])))
		_lan_rows.add_child(b)


func _exit_tree() -> void:
	_lan.stop()
