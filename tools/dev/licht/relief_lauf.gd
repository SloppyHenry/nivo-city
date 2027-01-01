extends "res://tools/dev/licht/gehweg_licht_lauf.gd"
## Sequence for [code]relief.gd[/code].

const SHOTS := "user://relief/"
const LOOKS: Dictionary[String, Vector2] = {
	"0_heute": Vector2.ZERO,
	"1_maessig": PavingRelief.MODERATE,
	"2_kraeftig": PavingRelief.STRONG,
}


func _views(xf: Transform3D, door: Vector3, lamp: Vector3) -> Dictionary:
	var out := super(xf, door, lamp)
	out.erase("front")
	out["nah"] = [xf * (door + Vector3(3.5, 0.32, -3.2)), xf * (door + Vector3(-1.0, 0.05, -1.8))]
	return out


func _compare(view: Array, label: String) -> void:
	StreetLight.use(true, get_tree())
	var sum: Dictionary[String, float] = {}
	for turn: int in TURNS:
		for look: String in LOOKS:
			PavingRelief.use(LOOKS[look])
			sum[look] = sum.get(look, 0.0) + await _picture(view, "%s_%s" % [label, look]) / TURNS
	print("GEHWEG MITTEL %s: %s" % [label, sum])


func _save(label: String) -> void:
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")
