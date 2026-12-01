class_name MultiplayerScreen
extends MenuScreen
## „Mehrspieler“: Name, Port und Verschlüsselung; „Hosten“ führt zur Kartenwahl,
## „Beitreten“ fragt erst beim Server nach und sucht die passende eigene Karte.
## Die Eingaben stehen in den Einstellungen (Sektion `network`).

## Hosten mit den gespeicherten Angaben.
signal host_chosen
## Beitreten ist möglich; [param dir] ist der eigene Ordner der Karte des Servers.
signal join_ready(dir: String)

const HINT := "Tab oder ↑↓ Auswahl · Esc zurück"

var name_edit: LineEdit
var port_edit: LineEdit
var address_edit: LineEdit
var tls_check: CheckButton
var host_button: Button
var join_button: Button
var look_button: Button
## Offener Charakter-Editor; sonst null.
var look_editor: AvatarEditor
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
	tls_check = CheckButton.new()
	tls_check.text = "Verschlüsselt (TLS)"
	tls_check.button_pressed = net.tls
	list.add_child(tls_check)
	look_button = add_button("Aussehen …", _on_look)
	host_button = add_button("Hosten …", _on_host)
	address_edit = _field("Adresse zum Beitreten", net.address, NetworkSettings.MAX_ADDRESS)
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
	GameContext.net_tls = net.tls
	var avatar := AvatarStore.avatar()
	if not avatar.is_empty():
		GameContext.pending_profile = {"name": net.player_name, "avatar": avatar}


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
	net.tls = tls_check.button_pressed
	Settings.commit(&"network")
	Settings.save()
	return true


## Figur für den Mehrspieler wählen; der Name kommt aus dem Feld darüber.
func _on_look() -> void:
	if _probe != null or not _store():
		return
	var name_now: String = Settings.data.network.player_name
	look_editor = AvatarEditor.new(NewGameFlow.suggestion(), name_now, true, "Übernehmen")
	look_editor.confirmed.connect(
		func(player_name: String, avatar: Dictionary) -> void:
			AvatarStore.save(player_name, avatar)
			_close_look()
	)
	look_editor.cancelled.connect(_close_look)
	add_child(look_editor)


func _close_look() -> void:
	look_editor.queue_free()
	look_editor = null
	look_button.grab_focus()


func _on_host() -> void:
	if _probe == null and _store():
		host_chosen.emit()


func _on_join() -> void:
	if _probe != null or not _store():
		return
	var net: NetworkSettings = Settings.data.network
	status.text = "Frage %s:%d …" % [net.address, net.port]
	_probe = JoinProbe.new()
	_probe.answered.connect(_on_answer)
	_probe.failed.connect(_on_failed)
	add_child(_probe)
	var tls: TLSOptions = NetTls.client_options() if net.tls else null
	_probe.ask(NetLink.connect_to(net.address, net.port, tls), net.player_name)


func _on_answer(map: Dictionary) -> void:
	_drop_probe()
	var dir := MapMatch.find(map)
	if dir.is_empty():
		status.text = MapMatch.mismatch_text(map)
		return
	status.text = "Lade „%s“ …" % str(map.get("name", ""))
	join_ready.emit(dir)


func _on_failed(text: String) -> void:
	_drop_probe()
	status.text = text


## Die Frage darf noch ihren Abschied senden, bevor der Node verschwindet.
func _drop_probe() -> void:
	if _probe != null:
		_probe.queue_free()
		_probe = null
