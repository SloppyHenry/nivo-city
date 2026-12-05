class_name NewGameFlow
extends Control
## „Neues Spiel“: Charakter-Editor (nur die Figur; den Namen fragt erst der Mehrspieler),
## danach die Kartenwahl. „Zurück“ führt
## von der Karte in den Editor und vom Editor ins Hauptmenü ([signal closed]).

signal closed
## Karte gewählt; [param profile] = {name, avatar}.
signal map_chosen(dir: String, profile: Dictionary)
signal build_new(profile: Dictionary)

var editor: AvatarEditor
## null, solange der Editor vorn ist.
var picker: MapPicker
var _profile: Dictionary = {}


func _ready() -> void:
	name = "NewGameFlow"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor = AvatarEditor.new(suggestion(), "", true)
	editor.confirmed.connect(_on_confirmed)
	editor.cancelled.connect(closed.emit)
	add_child(editor)


## Zuletzt bestätigte Figur, sonst die Standardfigur.
static func suggestion() -> AvatarConfig:
	var stored := AvatarStore.avatar()
	return AvatarProfile.config(stored) if not stored.is_empty() else AvatarConfig.new()


## Zuletzt benutzter Name, sonst der aus dem Mehrspieler-Menü (bedienbar ohne Tastatur).
static func suggested_name() -> String:
	var stored := AvatarStore.player_name()
	return stored if not stored.is_empty() else Settings.data.network.player_name


func _on_confirmed(_unused: String, avatar: Dictionary) -> void:
	var player_name := suggested_name()
	AvatarStore.save(player_name, avatar)
	_profile = {"name": player_name, "avatar": avatar}
	picker = MapPicker.new()
	picker.map_chosen.connect(func(dir: String) -> void: map_chosen.emit(dir, _profile))
	picker.build_new.connect(func() -> void: build_new.emit(_profile))
	picker.closed.connect(_back_to_editor)
	editor.visible = false
	add_child(picker)


func _back_to_editor() -> void:
	picker.queue_free()
	picker = null
	editor.visible = true
	editor.focus_first()
