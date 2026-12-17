class_name NivoPlace
extends Node
## Tells the coordinator where the Nivo account is playing right now, so the phone app
## (NivOS) can follow: a server (`konten_ziel`) or this game's phone endpoint
## (`nivo://handy/<id>`). Lives under the tree root across scene changes and renews the
## report every minute (the coordinator forgets it after 150 s). Without a device login
## ([CentralLogin]) nothing is reported.

const RENEW_SECONDS := 60.0

## {ziel, adressen?, relay?, name?}; empty = not in a game.
var place: Dictionary = {}
var _wait: float = 0.0


## Reports [param where] (see [member place]); {} = left the game.
static func report(tree: SceneTree, where: Dictionary) -> void:
	if tree == null:
		return
	var node := tree.root.get_node_or_null(^"NivoPlace") as NivoPlace
	if node == null:
		if where.is_empty():
			return
		node = NivoPlace.new()
		node.name = "NivoPlace"
		tree.root.add_child.call_deferred(node)
	node.place = where
	node._send()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if place.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_send()


func _send() -> void:
	_wait = RENEW_SECONDS
	var device := CentralLogin.read()
	if device.is_empty():
		return
	var body := place.duplicate()
	if body.is_empty():
		body = {"ziel": ""}
	body["geraet_token"] = str(device["geraet"])
	var web := ServiceAccountClient.new()
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(web)
	web.open(str(device["koordinator"]))
	web.finished.connect(func(_r: Dictionary) -> void: web.queue_free())
	web.post_raw.call_deferred("konto/ort", body)
