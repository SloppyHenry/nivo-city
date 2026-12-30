class_name HomePets
extends RefCounted
## The own pets at home in a bought apartment or house: they sit on free spots of the room, clear
## of furniture and walls (the spots come from the rules, `einrichtung_haustier.rs`).

const PREFIX := "Tier_"


## Puts those of [param pets] (`state.pets.liste`) that are at home into the room furnished as
## [param stand]; [param frame]: node at the middle of the room.
static func show(frame: Node3D, stand: Dictionary, pets: Array) -> void:
	if frame == null:
		return
	for old: Node in frame.get_children():
		if old.name.begins_with(PREFIX):
			frame.remove_child(old)
			old.queue_free()
	var living := pets.filter(_at_home)
	if living.is_empty():
		return
	var spots := HomeRules.pet_spots(stand, living.size())
	for i: int in mini(living.size(), spots.size()):
		var pet: Dictionary = living[i]
		var kind := PetRules.kind(str(pet["art"]))
		var furs: Array = kind.get("felle", [])
		var fur := int(pet.get("fell", 0))
		var body := PetBody.new()
		body.name = PREFIX + str(pet["id"])
		frame.add_child(body)
		body.setup(
			str(pet["art"]),
			str(furs[fur]) if fur < furs.size() else "",
			false,
			str(kind.get("laut", ""))
		)
		var at := frame.to_global(Vector3(spots[i][0], HomeEditorSnap.FLOOR_Y, spots[i][1]))
		body.show_at(Vector2(at.x, at.z), at.y, PetBody.Act.SIT, 0.0)
		body.face(PI * 0.5 * float(i))


static func _at_home(pet: Dictionary) -> bool:
	var kind := PetRules.kind(str(pet.get("art", "")))
	return str(pet.get("ort", "")) == "daheim" and bool(kind.get("wohnung", true))
