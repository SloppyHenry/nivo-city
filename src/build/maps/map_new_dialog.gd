class_name MapNewDialog
extends PanelContainer
## Dialog „Neue Karte“ (B6-B): Name, Größe, Vorlage und Startwert. Meldet die
## Auswahl nach oben; die Sitzung legt die Karte an und lädt die Welt neu.

signal created(kind: StringName, size_km: int, seed: int, display_name: String)
signal closed

const KINDS: Array = [
	[MapTemplates.KIND_EMPTY, "Leer"],
	[MapTemplates.KIND_CROSS, "Hauptachsen"],
	[MapTemplates.KIND_NEONTAL, "Neontal heute"],
	[MapTemplates.KIND_GENERATED, "Generiert"],
]
const SIZES: Array = [1, 2, 3]

var _name: LineEdit
var _size: OptionButton
var _kind: OptionButton
var _seed: SpinBox


func _ready() -> void:
	theme = NeonThemeBuilder.build()
	name = "NeuDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	add_child(box)
	_name = _line(box, "FeldName", "Name der neuen Karte")
	_size = _options(box, "FeldGroesse", ["1 km", "2 km", "3 km"])
	var kind_labels: Array[String] = []
	for k: Array in KINDS:
		kind_labels.append(str(k[1]))
	_kind = _options(box, "FeldVorlage", kind_labels)
	_seed = _spin(box, "FeldSeed")
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row, "BtnWuerfeln", "Würfeln", _on_dice)
	_button(row, "BtnErstellen", "Erstellen", _on_create)
	_button(row, "BtnAbbrechen", "Abbrechen", closed.emit)


func _line(parent: Node, node_name: String, tip: String) -> LineEdit:
	var line := LineEdit.new()
	line.name = node_name
	line.placeholder_text = tip
	line.tooltip_text = tip
	line.max_length = 200
	line.custom_minimum_size = Vector2(210.0, 0.0)
	parent.add_child(line)
	return line


func _options(parent: Node, node_name: String, labels: Array) -> OptionButton:
	var opt := OptionButton.new()
	opt.name = node_name
	for label: String in labels:
		opt.add_item(label)
	parent.add_child(opt)
	return opt


func _spin(parent: Node, node_name: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = 0.0
	spin.max_value = 2147483647.0
	spin.step = 1.0
	parent.add_child(spin)
	return spin


func _button(parent: Node, node_name: String, label: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = label
	b.pressed.connect(cb)
	parent.add_child(b)


## Dialog mit einem Vorschlag für den Namen öffnen.
func open(suggestion: String = "") -> void:
	_name.text = suggestion
	visible = true
	_name.grab_focus()


func _on_dice() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_unix_time_from_system() * 1000000.0)
	_seed.value = float(rng.randi_range(0, 999999))


func _on_create() -> void:
	var label := _name.text.strip_edges()
	if label.is_empty():
		return
	created.emit(
		KINDS[_kind.selected][0] as StringName,
		SIZES[_size.selected] as int,
		int(_seed.value),
		label
	)
	visible = false
