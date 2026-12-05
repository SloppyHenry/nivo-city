class_name MyServers
extends MenuScreen
## „Meine Server“: Server ohne Portfreigabe, die schon einmal geklappt haben ([FernStore]).
## Zeigt Name, Code und ob der Server gerade online ist (fragt den Koordinator,
## `GET /v1/aufloesen/<id>`); Auswahl übernimmt die volle ID, „Vergessen“ löscht den Eintrag.

## Der Spieler hat [param address] (volle Server-ID) gewählt.
signal chosen(address: String)

const HINT := "↑↓ Auswahl · Enter übernehmen · Esc zurück"
const PAD_HINT := "Steuerkreuz Auswahl · A übernehmen · B zurück"
const EMPTY := "Noch keine. Server mit Code (NIVO-…) landen hier, sobald der Beitritt einmal klappt."
## Höchstens so viele Server auf einmal beim Koordinator nachfragen (Bremse 30/min).
const MAX_LOOKUPS := 20

var status := Label.new()
var _rows := VBoxContainer.new()


func _init() -> void:
	super._init("MEINE SERVER", HINT, PAD_HINT)
	name = "MyServers"
	limit_height(240.0)


func _ready() -> void:
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 300.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	list.add_child(_rows)
	show_servers(FernStore.servers())


## Eine Zeile für [param entry] aus [method FernStore.servers]; [param online] null = unbekannt.
static func line(entry: Dictionary, online: Variant) -> String:
	var title := str(entry["name"]) if not str(entry["name"]).is_empty() else "Server"
	var parts: Array[String] = [title]
	parts.append(
		str(entry["code"]) if not str(entry["code"]).is_empty() else str(entry["id"]).left(12) + "…"
	)
	if online is Dictionary:
		var info := online as Dictionary
		var on := bool(info.get("online", false))
		parts.append("online" if on else "offline")
		if on and info.has("spieler"):
			parts.append("%d/%d" % [int(info.get("spieler", 0)), int(info.get("max", 0))])
		if bool(info.get("passwort", false)) and not entry["token"]:
			parts.append("Passwort")
	return " · ".join(parts)


func show_servers(entries: Array[Dictionary]) -> void:
	for c: Node in _rows.get_children():
		c.queue_free()
	status.text = EMPTY if entries.is_empty() else ""
	for i: int in entries.size():
		var entry := entries[i]
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = line(entry, null)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: chosen.emit(str(entry["id"])))
		row.add_child(b)
		var drop := Button.new()
		drop.text = "Vergessen"
		drop.pressed.connect(_forget.bind(str(entry["id"])))
		row.add_child(drop)
		_rows.add_child(row)
		if i < MAX_LOOKUPS:
			_look_up(entry, b)
	if not entries.is_empty():
		(_rows.get_child(0).get_child(0) as Button).grab_focus()


func _forget(id: String) -> void:
	FernStore.forget(id)
	show_servers(FernStore.servers())


## Fragt den Koordinator, ob der Server online ist (nur Lesen, kein Verbindungsaufbau).
func _look_up(entry: Dictionary, b: Button) -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(
		func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			http.queue_free()
			if not is_instance_valid(b):
				return
			var data: Variant = JSON.parse_string(body.get_string_from_utf8())
			if result == HTTPRequest.RESULT_SUCCESS and code == 200 and data is Dictionary:
				b.text = line(entry, data)
			elif code == 404:
				b.text = line(entry, {"online": false})
	)
	var url := "%s/v1/aufloesen/%s" % [FernAddress.coordinator(), str(entry["id"]).uri_encode()]
	if http.request(url) != OK:
		http.queue_free()
