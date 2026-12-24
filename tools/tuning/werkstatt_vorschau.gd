extends SceneTree
## Pictures of the car workshop without a game (the tour is werkstatt_rundgang.gd, loaded only
## once the autoloads exist).
## Usage: godot --path . -s res://tools/tuning/werkstatt_vorschau.gd -- <output folder> [autos]

const TOUR := "res://tools/tuning/werkstatt_rundgang.gd"


func _initialize() -> void:
	root.add_child((load(TOUR) as GDScript).new() as Node)
