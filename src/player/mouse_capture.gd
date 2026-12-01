class_name MouseCapture
extends Node
## Fängt den Zeiger, solange zu Fuß gespielt wird, und gibt ihn in Menüs, beim Laden und bei
## Pause wieder frei. Menüs melden sich über die Gruppe [constant OVERLAY_GROUP].

const OVERLAY_GROUP := &"menu_overlay"


func _init() -> void:
	name = "MouseCapture"
	process_mode = Node.PROCESS_MODE_ALWAYS


## Ist gerade ein Menü, die Pause oder der Ladebildschirm im Weg?
static func blocked(tree: SceneTree) -> bool:
	if tree.paused or WorldLoadScreen.is_active() or SceneRouter.is_busy():
		return true
	for node: Node in tree.get_nodes_in_group(OVERLAY_GROUP):
		if (node as CanvasItem).is_visible_in_tree():
			return true
	return false


func _process(_delta: float) -> void:
	var mode := Input.MOUSE_MODE_VISIBLE if blocked(get_tree()) else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
