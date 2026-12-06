extends SceneTree
var _f: int = 0


func _initialize() -> void:
	LocalAccounts.current = {"konto": "konto_dev", "nick": "Dev"}  # without the login form
	change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")


func _process(_d: float) -> bool:
	_f += 1
	if _f == 120:
		root.get_texture().get_image().save_png(".tmp/shots/menu1.png")
	if _f == 1500:
		root.get_texture().get_image().save_png(".tmp/shots/menu2.png")
		return true
	return false
