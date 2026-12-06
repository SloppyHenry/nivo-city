class_name AccessDialog
extends MenuScreen
## Access dialog for servers with a server password (docs/multiplayer/REMOTE_ACCESS.md,
## "Server password"): asks for the password; the game only keeps it until the program
## ends, afterwards the access token applies.

## Password entered; the caller tries again.
signal submitted(password: String)

const HINT := "Enter bestätigen · Esc zurück"
const MAX_LENGTH := 64

var edit := LineEdit.new()
var _note := Label.new()


## [param text]: message from the server, e.g. "Passwort falsch."
func _init(server_name: String = "", text: String = "") -> void:
	super._init("ZUGANG", HINT, HINT)
	name = "AccessDialog"
	limit_height(160.0)
	_note.text = text if not text.is_empty() else "Dieser Server braucht ein Passwort."
	if not server_name.is_empty():
		_note.text = "%s\n%s" % [server_name, _note.text]
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 240.0


func _ready() -> void:
	list.add_child(_note)
	edit.secret = true
	edit.max_length = MAX_LENGTH
	edit.placeholder_text = "Serverpasswort"
	PadKeyboard.attach(edit, "")
	edit.text_submitted.connect(func(_t: String) -> void: _submit())
	list.add_child(edit)
	var show := CheckButton.new()
	show.text = "Anzeigen"
	show.toggled.connect(func(on: bool) -> void: edit.secret = not on)
	list.add_child(show)
	add_button("Verbinden", _submit)
	edit.grab_focus()


func _submit() -> void:
	if edit.text.is_empty():
		return
	submitted.emit(edit.text)
