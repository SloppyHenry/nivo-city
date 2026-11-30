class_name GameSetup
extends RefCounted
## Baut Server und Client in die Spielwelt ein und verbindet beide über einen [LocalLink].


## Legt [GameHost] und [GameClient] als Kinder von [param world] an.
static func attach(world: Node) -> void:
	var ends := LocalLink.pair()
	var host := GameHost.new()
	host.name = "GameHost"
	host.setup(ends[1])
	world.add_child(host)
	var client := GameClient.new()
	client.name = "GameClient"
	client.setup(ends[0])
	world.add_child(client)
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	modes.pose_changed.connect(client.report_movement)
	var status := StatusLine.new()
	world.get_node("Hud").add_child(status)
	client.state_changed.connect(status.show_state)
