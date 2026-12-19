class_name PetCompanion
extends Node
## The own pet along: shown beside the figure on foot ([PetFollower]), riding along unseen in
## a car or taxi, and waiting outside where it may not come in (the donkey). The section
## `tiere` comes with the server's state; nothing here changes it.

var modes: PlayerModeSwitch
var client: GameClient
var interiors: InteriorGame
var scene: Node3D
## The pet along as {id, art, fell, name}; {} without one.
var along: Dictionary = {}
var follower: PetFollower = null


func setup(
	p_modes: PlayerModeSwitch, p_client: GameClient, p_interiors: InteriorGame, p_scene: Node3D
) -> void:
	modes = p_modes
	client = p_client
	interiors = p_interiors
	scene = p_scene
	client.state_changed.connect(show_state)


## Takes the pet along from [param state]; rebuilds the body when it changed.
func show_state(state: ClientState) -> void:
	var now := along_of(state.pets)
	if now == along:
		return
	along = now
	if follower != null:
		follower.queue_free()
		follower = null
	if along.is_empty() or not PetFollower.available():
		return
	follower = PetFollower.new()
	follower.name = "EigenesTier"
	scene.add_child(follower)
	follower.setup(along, str(state.player_id).hash())


## The pet along in section [param pets] as {id, art, fell (name), name}; {} without one.
static func along_of(pets: Dictionary) -> Dictionary:
	for t: Variant in pets.get("liste", []):
		var pet: Dictionary = t
		if str(pet.get("ort", "")) == "dabei":
			var felle: Array = PetRules.kind(str(pet["art"])).get("felle", [])
			var fur := int(pet.get("fell", 0))
			var fur_name := str(felle[fur]) if fur < felle.size() else ""
			return {"id": pet["id"], "art": pet["art"], "fell": fur_name, "name": pet["name"]}
	return {}


## Whether the pet may be where the figure is (the donkey stays outside buildings).
func allowed_here() -> bool:
	if interiors == null or interiors.place.is_empty():
		return true
	return bool(PetRules.kind(str(along.get("art", ""))).get("wohnung", true))


func _physics_process(delta: float) -> void:
	if follower == null:
		return
	var avatar := modes.avatar
	var on_foot := modes.mode == PlayerModeSwitch.Mode.FUSS and avatar != null
	var shown := on_foot and allowed_here()
	follower.set_shown(shown)
	if shown:
		var speed := follower.speed_of(avatar.position, delta)
		follower.follow(avatar.position, avatar.yaw, speed, delta)
