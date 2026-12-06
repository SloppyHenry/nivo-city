class_name HostDialog
extends MenuScreen
## Host dialog (docs/multiplayer/REMOTE_ACCESS.md, "Listen server"): maximum (default 8),
## server password with a show button, "without password", "Show in public list" (default off). Friends
## then come in via the server code, without port forwarding.

## Confirmed; the values are in [member last] and go into the context with [method apply].
signal confirmed

const HINT := "Tab Auswahl · Enter starten · Esc zurück"
const WARN_ABOVE := 8
const NOTE := (
	"Freunde treten mit dem Server-Code bei, eine Portfreigabe ist nicht nötig. "
	+ "Fragt das System nach eingehenden Verbindungen, bitte erlauben; sonst läuft es "
	+ "eher über das Relay. Gäste sehen deine IP-Adresse, wenn sie direkt verbunden sind."
)

## Letzte Wahl: {max, password, no_password, public}.
static var last: Dictionary = {}

var max_edit: LineEdit
var password_edit: LineEdit
var no_password := CheckButton.new()
var public := CheckButton.new()
var _warn := Label.new()


func _init() -> void:
	super._init("HOSTEN", HINT, HINT)
	name = "HostDialog"
	limit_height(300.0)


## Takes the last choice into [GameContext] (after [method MultiplayerScreen.apply_to_context]).
static func apply() -> void:
	GameContext.net_max = int(last.get("max", FernHost.DEFAULT_MAX))
	GameContext.net_password = str(last.get("password", ""))
	GameContext.net_public = bool(last.get("public", false))
	GameContext.net_no_password = bool(last.get("no_password", false))
	if GameContext.net_no_password:
		GameContext.net_password = ""
	last.erase("password")


func _ready() -> void:
	max_edit = _edit("Höchstzahl Gäste", str(last.get("max", FernHost.DEFAULT_MAX)), 2)
	max_edit.text_changed.connect(func(_t: String) -> void: _check())
	password_edit = _edit("Serverpasswort (leer = wie zuletzt)", "", 64)
	password_edit.secret = true
	var show := CheckButton.new()
	show.text = "Passwort anzeigen"
	show.toggled.connect(func(on: bool) -> void: password_edit.secret = not on)
	list.add_child(show)
	no_password.text = "Ohne Passwort"
	no_password.button_pressed = bool(last.get("no_password", false))
	list.add_child(no_password)
	public.text = "In öffentlicher Liste zeigen"
	public.button_pressed = bool(last.get("public", false))
	list.add_child(public)
	var note := Label.new()
	note.text = NOTE
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 260.0
	note.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(note)
	_warn.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn.custom_minimum_size.x = 260.0
	list.add_child(_warn)
	add_button("Starten", _confirm)
	max_edit.grab_focus()
	_check()


func _edit(label: String, value: String, length: int) -> LineEdit:
	var caption := Label.new()
	caption.text = label
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(caption)
	var edit := LineEdit.new()
	edit.text = value
	edit.max_length = length
	PadKeyboard.attach(edit, "0123456789" if length == 2 else "")
	list.add_child(edit)
	return edit


func _count() -> int:
	return clampi(max_edit.text.to_int(), 1, ServerCore.MAX_GUESTS)


func _check() -> void:
	_warn.text = (
		"Mehr als %d Gäste brauchen viel Upload; im WLAN kann es ruckeln." % WARN_ABOVE
		if _count() > WARN_ABOVE
		else ""
	)


func _confirm() -> void:
	var password := password_edit.text
	if not password.is_empty() and password.length() < 4:
		_warn.text = "Das Passwort braucht mindestens 4 Zeichen."
		return
	last = {
		"max": _count(),
		"password": password,
		"no_password": no_password.button_pressed,
		"public": public.button_pressed,
	}
	confirmed.emit()
