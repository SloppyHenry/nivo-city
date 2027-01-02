class_name CitizenLoose
extends RefCounted
## What a citizen wears or holds loosely: hat, phone and the open umbrella stay in the water
## ([Flotsam]) when they fall in. Also picks hair and hat of a profile.

## [[part, kind of [Flotsam]], ...]
var _parts: Array[Array] = []


func add(part: Node3D, kind: Flotsam.Kind) -> void:
	if part != null:
		_parts.append([part, kind])


## Everything seen on [param owner] goes, with a little of the fall.
func let_go(owner: Node3D, umbrella: Node3D) -> void:
	var all := _parts.duplicate()
	if umbrella != null and umbrella.visible:
		all.append([umbrella, Flotsam.Kind.UMBRELLA])
	for i: int in all.size():
		var aside := Vector3(0.5 - i * 0.6, 1.2, 0.4).rotated(Vector3.UP, owner.rotation.y)
		Flotsam.lose(owner.get_parent(), all[i][0], all[i][1], aside)


static func hair_id(profile: CitizenProfile) -> String:
	match profile.hair_style:
		CitizenProfile.HairStyle.SHORT:
			return "kurz"
		CitizenProfile.HairStyle.LONG:
			return "lang"
		CitizenProfile.HairStyle.BUN:
			return "dutt"
		CitizenProfile.HairStyle.MOHAWK:
			return "iro"
		_:
			return "glatze"


static func hat_id(profile: CitizenProfile) -> String:
	var phones := profile.accessory == CitizenProfile.Accessory.HEADPHONES
	var rolled := "cap" if profile.hair_style == CitizenProfile.HairStyle.CAP else "keine"
	return profile.hat if profile.hat else "kopfhoerer" if phones else rolled
