class_name PetHome
extends Node
## Pets in the own apartment and the way to the pet screen ([PetPanel]): a notice of the animal
## shelter on the wall beside the door, basket and bowl below it where pets live, the pets at
## home sitting there, and F (pad X) in front of the notice, the basket, a pet at home or the
## pet along.

## Notice on the door wall: this far beside the door opening (m), its middle this high.
const NOTICE_GAP := 0.35
const NOTICE_HEIGHT := 1.45
const NOTICE_SIZE := Vector2(0.7, 0.5)
## The basket sits below the notice, this far out from the wall.
const BASKET_OFF_WALL := 0.5
const DOOR_HALF := 0.5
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
	_prompt = ActionPrompt.use_key("PetPrompt", _prompt_verb)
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
	home.pets_aimed = not _target().is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible:
		return
	if not event.is_action_pressed("interact"):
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
	if avatar == null or modes.mode != PlayerModeSwitch.Mode.FUSS or home.garage_aimed:
		return {}
	# At the apartment door F leaves; only what is nearer than the door and faced comes first.
	var gap := home.door_gap(avatar.position)
	var at_door := gap <= InteriorHome.DOOR_REACH
	if (
		not at_door
		and companion != null
		and companion.follower != null
		and companion.follower.body.visible
	):
		if _near(companion.follower.body.global_position, PET_REACH, false):
			return {"text": str(companion.along["name"]), "id": str(companion.along["id"])}
	for i: int in _pets.size():
		if is_instance_valid(_pets[i]) and _beside_door(_pets[i].global_position, PET_REACH, gap):
			return {"text": _pet_names[i], "id": _pet_ids[i]}
	if _props != null and home.furnishing.aimed == null:
		for node: Node3D in [_notice, _basket]:
			if _near(node.global_position, minf(REACH, gap), true):
				return {"text": "Tiere", "id": ""}
	return {}


## In reach; at the apartment door only if faced and nearer than the door ([param gap] m away).
func _beside_door(at: Vector3, reach: float, gap: float) -> bool:
	return before_door(modes.avatar.position, modes.avatar.yaw, at, reach, gap)


static func before_door(figure: Vector3, yaw: float, at: Vector3, reach: float, gap: float) -> bool:
	return in_reach(figure, yaw, at, minf(reach, gap), gap <= InteriorHome.DOOR_REACH)


func _near(at: Vector3, reach: float, facing: bool) -> bool:
	return in_reach(modes.avatar.position, modes.avatar.yaw, at, reach, facing)


## Is [param at] within [param reach] of a figure, and in front of it if [param facing]?
static func in_reach(figure: Vector3, yaw: float, at: Vector3, reach: float, facing: bool) -> bool:
	var delta := Vector2(at.x - figure.x, at.z - figure.z)
	if delta.length() > reach or absf(at.y - figure.y) > 2.0:
		return false
	return not facing or Vector2(sin(yaw), cos(yaw)).dot(delta.normalized()) >= FACING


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
	var wall := _wall_spot(out)
	# The notice hangs on the door wall, the basket stands below it: both off the walkway.
	_notice = PetProps.notice()
	_props.add_child(_notice)
	_notice.position = wall + Vector3.UP * NOTICE_HEIGHT
	_notice.basis = Basis.looking_at(out, Vector3.UP)
	_basket = PetProps.basket()
	_props.add_child(_basket)
	_basket.position = wall - out * BASKET_OFF_WALL
	HomeUseAim.add_rival(_notice, REACH)
	HomeUseAim.add_rival(_basket, REACH)


## Side of the door the notice hangs on: 1 or -1 along the wall, where there is more room.
static func notice_side(room: InteriorRoom) -> float:
	var out := room.door_outward()
	var along := Vector3(-out.z, 0.0, out.x)
	var door := room.door_point()
	var b := room.model.bounds.grow(-0.6)
	return 1.0 if HomePlace.reach(b, door, along) >= HomePlace.reach(b, door, -along) else -1.0


## Point on the floor at the inner face of the door wall, beside the door on its roomier side.
func _wall_spot(out: Vector3) -> Vector3:
	var along := Vector3(-out.z, 0.0, out.x)
	var door := _room.door_point()
	var b := _room.model.bounds.grow(-0.6)
	var side := notice_side(_room)
	var p := door + along * side * (DOOR_HALF + NOTICE_GAP + NOTICE_SIZE.x * 0.5)
	p.x = clampf(p.x, b.position.x, b.end.x)
	p.z = clampf(p.z, b.position.z, b.end.z)
	return _wall_face(p, out)


## [param p] moved onto the wall in direction [param out] (ray against the room at notice
## height); unchanged without a hit.
func _wall_face(p: Vector3, out: Vector3) -> Vector3:
	var space := _room.get_world_3d().direct_space_state
	var from := _room.to_global(p - out + Vector3.UP * NOTICE_HEIGHT)
	var to := _room.to_global(p + out * 1.5 + Vector3.UP * NOTICE_HEIGHT)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		return p
	var at := _room.to_local(hit["position"] as Vector3)
	return Vector3(at.x, p.y, at.z)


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
