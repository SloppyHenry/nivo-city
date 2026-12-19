class_name PetHome
extends Node
## Pets in the own apartment and the way to the pet screen ([PetPanel]): a notice of the animal
## shelter beside the door, basket and bowl where pets live, the pets at home sitting there,
## and F / E (pad X) in front of the notice, the basket, a pet at home or the pet along.

const HINT: Array[String] = ["F / E: %s", "X: %s"]
## Notice stand beside the basket (m along the door wall), basket inside the room.
const NOTICE_SIDE := -1.1
const NOTICE_SIZE := Vector2(0.7, 0.5)
const BASKET_IN := 2.2
const BASKET_SIDE := 1.2
const REACH := 1.4
const PET_REACH := 1.6
const FACING := 0.3
## Spots of the pets around the basket (m, room-local: x along the wall, z into the room).
const SPOTS: Array[Vector2] = [Vector2(0, 0), Vector2(0.7, 0.35), Vector2(-0.6, 0.45)]

var home: InteriorHome
var modes: PlayerModeSwitch
var client: GameClient
var panel: PetPanel
var companion: PetCompanion
var _room: InteriorRoom
var _props: Node3D
var _pets: Array[PetBody] = []
var _pet_ids: Array[String] = []
var _pet_names: Array[String] = []
var _notice: Node3D
var _basket: Node3D
var _shown_pets: Array = []
var _prompt: ActionPrompt


func setup(
	p_home: InteriorHome, p_modes: PlayerModeSwitch, hud: CanvasLayer, p_client: GameClient
) -> void:
	home = p_home
	modes = p_modes
	client = p_client
	_prompt = ActionPrompt.new()
	_prompt.name = "PetPrompt"
	_prompt.keys = "E"
	_prompt.pad_key = "X"
	_prompt.action = &"interact"
	_prompt.text_source = _prompt_verb
	hud.add_child(_prompt)
	client.state_changed.connect(func(_s: ClientState) -> void: _show_pets())


func _prompt_verb() -> String:
	if panel != null and panel.visible:
		return ""
	var target := _target()
	return "" if target.is_empty() else str(target["text"])


func _physics_process(_delta: float) -> void:
	var room := home.room() if home.is_inside() else null
	if _broken():
		_room = room  # the room was freed with the corner in it: build anew
		_build_props()
		_show_pets()
	if room != _room:
		_room = room
		_build_props()
		_show_pets()


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible:
		return
	var k := event as InputEventKey
	var e_key := k != null and k.pressed and not k.echo and k.physical_keycode == KEY_E
	if not (event.is_action_pressed("interact") or e_key):
		return
	var target := _target()
	if target.is_empty():
		return
	get_viewport().set_input_as_handled()
	panel.open(str(target["id"]))


## The corner or a pet of it was freed with the room (left, floor changed).
func _broken() -> bool:
	if _props == null:
		return false
	if not is_instance_valid(_props) or not is_instance_valid(_basket):
		return true
	for body: Variant in _pets:
		if not is_instance_valid(body):
			return true
	return false


## What the figure stands at: {text, id} for a pet ("" id for the notice/basket); {} nothing.
func _target() -> Dictionary:
	var avatar := modes.avatar
	if avatar == null or modes.mode != PlayerModeSwitch.Mode.FUSS:
		return {}
	if companion != null and companion.follower != null and companion.follower.body.visible:
		if _near(companion.follower.body.global_position, PET_REACH, false):
			return {"text": str(companion.along["name"]), "id": str(companion.along["id"])}
	for i: int in _pets.size():
		if is_instance_valid(_pets[i]) and _near(_pets[i].global_position, PET_REACH, false):
			return {"text": _pet_names[i], "id": _pet_ids[i]}
	if _props != null:
		for node: Node3D in [_notice, _basket]:
			if _near(node.global_position, REACH, true):
				return {"text": "Tiere", "id": ""}
	return {}


func _near(at: Vector3, reach: float, facing: bool) -> bool:
	var avatar := modes.avatar
	var delta := Vector2(at.x - avatar.position.x, at.z - avatar.position.z)
	if delta.length() > reach or absf(at.y - avatar.position.y) > 2.0:
		return false
	return not facing or Vector2(sin(avatar.yaw), cos(avatar.yaw)).dot(delta.normalized()) >= FACING


func _build_props() -> void:
	_pets.clear()
	_pet_ids.clear()
	_pet_names.clear()
	_shown_pets = []
	if _props != null and is_instance_valid(_props):
		_props.queue_free()
	_props = null
	if _room == null or _room.model == null:
		return
	_props = Node3D.new()
	_props.name = "Tierecke"
	_room.add_child(_props)
	var out := _room.door_outward()
	var along := Vector3(-out.z, 0.0, out.x)
	_basket = PetProps.basket()
	_props.add_child(_basket)
	_basket.position = _basket_spot(out, along)
	# A free-standing notice beside the basket, its writing facing the door.
	_notice = PetProps.notice(NOTICE_SIZE)
	_props.add_child(_notice)
	_notice.position = _basket.position + along * NOTICE_SIDE
	_notice.basis = Basis.looking_at(-out, Vector3.UP)


## Basket spot inside the room, kept off the walls.
func _basket_spot(out: Vector3, along: Vector3) -> Vector3:
	var p := _room.door_point() - out * BASKET_IN + along * BASKET_SIDE
	var b := _room.model.bounds.grow(-0.6)
	p.x = clampf(p.x, b.position.x, b.end.x)
	p.z = clampf(p.z, b.position.z, b.end.z)
	return p


## The pets at home that live in the apartment, sitting around the basket.
func _show_pets() -> void:
	var living: Array = []
	if _props != null and client.state != null:
		for pet: Variant in client.state.pets.get("liste", []):
			var p: Dictionary = pet
			var kind := PetRules.kind(str(p["art"]))
			if str(p.get("ort", "")) == "daheim" and bool(kind.get("wohnung", true)):
				living.append(p)
	if living == _shown_pets:
		return
	_shown_pets = living
	for body: Variant in _pets:
		if is_instance_valid(body):
			(body as Node).queue_free()
	_pets.clear()
	_pet_ids.clear()
	_pet_names.clear()
	for i: int in mini(living.size(), SPOTS.size()):
		_add_pet(living[i], SPOTS[i])


func _add_pet(pet: Dictionary, spot: Vector2) -> void:
	var kind := PetRules.kind(str(pet["art"]))
	var furs: Array = kind.get("felle", [])
	var body := PetBody.new()
	body.name = "Tier_%s" % str(pet["id"])
	_props.add_child(body)
	var fur := int(pet.get("fell", 0))
	body.setup(
		str(pet["art"]), str(furs[fur]) if fur < furs.size() else "", false, str(kind["laut"])
	)
	var basket := _basket.global_position
	var out := _room.global_basis * _room.door_outward()
	var along := Vector3(-out.z, 0.0, out.x)
	var at := basket + along * spot.x - out * spot.y
	body.show_at(Vector2(at.x, at.z), basket.y, PetBody.Act.SIT, 0.0)
	body.face(atan2(out.x, out.z))
	_pets.append(body)
	_pet_ids.append(str(pet["id"]))
	_pet_names.append(str(pet["name"]))
