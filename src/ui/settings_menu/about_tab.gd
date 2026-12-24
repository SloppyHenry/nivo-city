class_name AboutTab
extends VBoxContainer
## "Über" tab: version of the game and the way to the page "Mitwirkende & Lizenzen".

signal licenses_wanted

const TEXT := (
	"Musik, Klänge, Figuren, Schriften und Software von anderen: "
	+ "wer sie gemacht hat und unter welcher Lizenz sie stehen."
)

var _button: Button


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	add_child(NeonMenuStyle.heading("Nivo City v%s" % version))
	var text := Label.new()
	text.text = TEXT
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	add_child(text)
	_button = NeonMenuStyle.icon_button(&"info", LicensesScreen.TITLE)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_button.pressed.connect(licenses_wanted.emit)
	add_child(_button)


func first_focus() -> Control:
	return _button
