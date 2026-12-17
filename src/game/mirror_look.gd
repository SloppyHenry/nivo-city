class_name MirrorLook
extends Control
## The look editor at the bathroom mirror ([HomeMirror]): the same [AvatarEditor] as for a
## new game, over the world, with the name fixed. Single player pauses meanwhile.

signal closed

var client: GameClient
var _paused := false


## Opens the editor over [param parent] for [param game_client]'s figure.
static func open(parent: Node, game_client: GameClient) -> MirrorLook:
	var look := MirrorLook.new()
	look.client = game_client
	parent.add_child(look)
	return look


func _init() -> void:
	name = "MirrorLook"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiTheme.build()
	add_to_group(MouseCapture.OVERLAY_GROUP)


func _ready() -> void:
	var s := client.state
	var editor := AvatarEditor.new(AvatarProfile.config(s.avatar), s.name, true, "Übernehmen")
	editor.cancelled.connect(_close)
	editor.confirmed.connect(_on_look)
	add_child(editor)
	_paused = GameContext.net_mode == GameContext.Net.NONE and not get_tree().paused
	if _paused:
		get_tree().paused = true


## Sends the request like the pause menu did: the server answers once the game runs again.
func _on_look(player_name: String, avatar: Dictionary) -> void:
	if GameContext.net_mode != GameContext.Net.NONE:
		AvatarStore.save(player_name, avatar)
	client.request_avatar(avatar)
	_close()


func _close() -> void:
	if _paused:
		get_tree().paused = false
	closed.emit()
	queue_free()
