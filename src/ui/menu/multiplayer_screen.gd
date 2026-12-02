class_name MultiplayerScreen
extends MenuScreen
## „Mehrspieler“: Name und Port; „Hosten“ führt zur Kartenwahl,
## „Beitreten“ fragt erst beim Server nach, sucht die passende eigene Karte und lädt sie
## sonst herunter.
## Die Eingaben stehen in den Einstellungen (Sektion `network`).

## Hosten mit den gespeicherten Angaben.
signal host_chosen
## Beitreten ist möglich; [param dir] ist der eigene Ordner der Karte des Servers.
signal join_ready(dir: String)

const HINT := "Tab oder ↑↓ Auswahl · Esc zurück"

var name_edit: LineEdit
var port_edit: LineEdit
var address_edit: LineEdit
var host_button: Button
var join_button: Button
var status := Label.new()

var _probe: JoinProbe


func _init() -> void:
	super._init("MEHRSPIELER", HINT)
	name = "MultiplayerScreen"
	limit_height(230.0)


func _ready() -> void:
	var net: NetworkSettings = Settings.data.network
	name_edit = _field("Name", net.player_name, PlayerName.MAX_LENGTH)
	port_edit = _field("Port", str(net.port), 5)
	host_button = add_button("Hosten …", _on_host)
	address_edit = _field("Adresse zum Beitreten", net.address, NetworkSettings.MAX_ADDRESS)
	address_edit.placeholder_text = "192.168.1.5 oder wss://spiel.example.org"
	address_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	join_button = add_button("Beitreten", _on_join)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 240.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	name_edit.grab_focus()


## Übernimmt die gespeicherten Angaben als Wunsch an die Welt.
static func apply_to_context(mode: GameContext.Net) -> void:
	var net: NetworkSettings = Settings.data.network
	GameContext.reset()
	GameContext.net_mode = mode
	GameContext.net_name = net.player_name
	GameContext.net_address = net.address
	GameContext.net_port = net.port


## "" wenn die Eingaben taugen, sonst der Grund.
static func input_problem(player_name: String, port: String) -> String:
	var problem := PlayerName.problem(player_name)
	if not problem.is_empty():
		return problem
	var number := port.strip_edges().to_int()
	var ok := port.strip_edges().is_valid_int()
	if not ok or number < NetworkSettings.MIN_PORT or number > NetworkSettings.MAX_PORT:
		return (
			"Der Port liegt zwischen %d und %d."
			% [NetworkSettings.MIN_PORT, NetworkSettings.MAX_PORT]
		)
	return ""


func _field(label: String, value: String, length: int) -> LineEdit:
	var caption := Label.new()
	caption.text = label
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(caption)
	var edit := LineEdit.new()
	edit.text = value
	edit.max_length = length
	edit.gui_input.connect(_leave_field.bind(edit))
	list.add_child(edit)
	return edit


## ↑/↓ (auch Steuerkreuz) verlassen das Feld; sonst behielte es die Tasten.
func _leave_field(event: InputEvent, edit: LineEdit) -> void:
	var next: Control = null
	if event.is_action_pressed("ui_down"):
		next = edit.find_next_valid_focus()
	elif event.is_action_pressed("ui_up"):
		next = edit.find_prev_valid_focus()
	if next != null:
		edit.accept_event()
		next.grab_focus()


## Eingaben prüfen und speichern; false mit Meldung, wenn sie nicht taugen.
func _store() -> bool:
	var problem := input_problem(name_edit.text, port_edit.text)
	status.text = problem
	if not problem.is_empty():
		return false
	var net: NetworkSettings = Settings.data.network
	net.player_name = name_edit.text.strip_edges()
	net.port = port_edit.text.strip_edges().to_int()
	net.address = address_edit.text
	Settings.commit(&"network")
	Settings.save()
	return true


func _on_host() -> void:
	if _probe == null and _store():
		host_chosen.emit()


func _on_join() -> void:
	if _probe != null or not _store():
		return
	var net: NetworkSettings = Settings.data.network
	status.text = "Frage %s …" % net.address
	_probe = JoinProbe.new()
	_probe.answered.connect(_on_answer)
	_probe.failed.connect(_on_failed)
	_probe.progressed.connect(_on_progress)
	add_child(_probe)
	_probe.ask(NetLink.dial(net.address, net.port), net.player_name, net.address)


func _on_answer(map: Dictionary, dir: String) -> void:
	_drop_probe()
	status.text = "Lade „%s“ …" % str(map.get("name", ""))
	join_ready.emit(dir)


func _on_progress(ratio: float) -> void:
	status.text = "Karte wird vom Server geladen … %d %%" % roundi(ratio * 100.0)


func _on_failed(text: String) -> void:
	_drop_probe()
	status.text = text


## Die Frage darf noch ihren Abschied senden, bevor der Node verschwindet.
func _drop_probe() -> void:
	if _probe != null:
		_probe.queue_free()
		_probe = null
