class_name PetOthers
extends Node
## The pets other players have along: the server sends them with the figure (`profil`,
## `avatar.tier`); each machine lets them walk beside the figure itself, so no positions of
## pets go over the wire.

var others: RemotePlayers
var scene: Node3D
var _pets: Dictionary[String, PetFollower] = {}


func setup(p_others: RemotePlayers, p_client: GameClient, p_scene: Node3D) -> void:
	others = p_others
	scene = p_scene
	p_client.profile_received.connect(show_profile)
	p_client.players_changed.connect(_on_players)


## Takes the pet of [param player_id] from its figure [param avatar] (`tier`, may be missing).
func show_profile(player_id: String, _name: String, avatar: Dictionary) -> void:
	var shown: Dictionary = avatar.get("tier", {}) if avatar.get("tier") is Dictionary else {}
	var old: PetFollower = _pets.get(player_id)
	if old != null and old.shown == shown:
		return
	if old != null:
		old.queue_free()
		_pets.erase(player_id)
	if shown.is_empty() or not PetFollower.available():
		return
	var pet := PetFollower.new()
	pet.name = "Tier_%s" % player_id.validate_node_name()
	scene.add_child(pet)
	pet.setup(shown, player_id.hash())
	_pets[player_id] = pet


## The pet of [param player_id]; null without one.
func pet_of(player_id: String) -> PetFollower:
	return _pets.get(player_id)


func _on_players(list: Array) -> void:
	var present: Array[String] = []
	for entry: Variant in list:
		if entry is Dictionary:
			present.append(str((entry as Dictionary).get("id", "")))
	for id: String in _pets.keys():
		if not id in present:
			_pets[id].queue_free()
			_pets.erase(id)


func _physics_process(delta: float) -> void:
	for id: String in _pets:
		var pet := _pets[id]
		var fig := others.figure(id)
		var on_foot := (
			fig != null and fig.visible and fig.mode == PlayerModeSwitch.Mode.FUSS
		)
		pet.set_shown(on_foot)
		if on_foot:
			pet.follow(fig.position, fig.rotation.y, pet.speed_of(fig.position, delta), delta)
