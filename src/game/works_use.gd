class_name WorksUse
extends Node
## Connects the machinery of the works ([WorksState]) with the server ([WorksDesk]).

var client: GameClient


static func attach(game: Node, p_client: GameClient) -> void:
	var out := WorksUse.new()
	out.name = "WorksUse"
	out.client = p_client
	game.add_child(out)


func _ready() -> void:
	WorksState.forget()
	WorksState.wish = _send
	client.taxi_answered.connect(_on_answer)
	client.welcomed.connect(func(_s: ClientState) -> void: client.request(WorksMessage.ask))


func _exit_tree() -> void:
	WorksState.forget()


func _send(site: String, stop: int) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary:
			return WorksMessage.call_lift(id, player, site, stop)
	)


func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) == WorksMessage.WERK_STAND:
		WorksState.take(msg["anlagen"] as Array)
