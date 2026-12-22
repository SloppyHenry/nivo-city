class_name EscapeChain
extends RefCounted
## Esc and pad B go to the open mode first (pet screen, seat, look editor, home editor, lift
## panel), the pause menu only when no mode took the press. The game session sits last in the
## world and so gets Esc before them; it asks this chain before it pauses.
## Members of [constant GROUP] implement [code]escape_close() -> bool[/code]: true when they
## closed or stepped back.

const GROUP := &"escape_first"


## Lets the newest open mode take the press; true when one did.
static func take(tree: SceneTree) -> bool:
	return first(tree.get_nodes_in_group(GROUP))


## Asks [param nodes] (tree order) from the last one up; true when one took the press.
static func first(nodes: Array) -> bool:
	for i: int in range(nodes.size() - 1, -1, -1):
		var node := nodes[i] as Node
		if node != null and node.has_method(&"escape_close") and bool(node.call(&"escape_close")):
			return true
	return false


## Puts [param close] (returns true when it closed something) into the chain under [param owner].
static func hook(owner: Node, close: Callable) -> void:
	var node := Hook.new()
	node.name = "EscHook"
	node.close = close
	owner.add_child(node)


class Hook:
	extends Node
	var close: Callable

	func _init() -> void:
		add_to_group(GROUP)

	func escape_close() -> bool:
		return bool(close.call())
