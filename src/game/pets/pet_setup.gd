class_name PetSetup
extends RefCounted
## Puts the pets into the game world: the own pet along ([PetCompanion]), the other players'
## pets ([PetOthers]), the pet corner of the apartment ([PetHome]) and the pet screen
## ([PetPanel], reachable as `Hud/Tierpanel` for a shop).


## Wires everything to [param client]; called by [GameSetup] once the interiors exist.
static func attach(
	world: Node, client: GameClient, interiors: InteriorGame, others: RemotePlayers
) -> void:
	var hud := world.get_node("Hud") as CanvasLayer
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var modes := world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	var panel := PetPanel.new()
	hud.add_child(panel)
	client.state_changed.connect(panel.show_state)
	client.rejected.connect(panel.show_refusal)
	panel.requested.connect(client.request)
	var companion := PetCompanion.new()
	companion.name = "Haustier"
	world.add_child(companion)
	companion.setup(modes, client, interiors, scene)
	var pets := PetOthers.new()
	pets.name = "TiereAndererSpieler"
	world.add_child(pets)
	pets.setup(others, client, scene)
	var corner := PetHome.new()
	corner.name = "Tierecke"
	corner.panel = panel
	corner.companion = companion
	world.add_child(corner)
	corner.setup(interiors.home, modes, hud, client)
