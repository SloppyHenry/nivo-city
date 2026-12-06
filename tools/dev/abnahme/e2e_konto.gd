extends RefCounted
## Account helpers for the end-to-end tools.

const PW := "e2e-passwort-123"


## Own local accounts and sessions that never take over the real states.
static func prepare_local() -> void:
	LocalAccounts.root = "user://konten_lokal_e2e"
	LocalAccounts.old_saves = SaveGame.root
	LocalAccounts.old_avatar = AvatarStore.path
	SessionStore.path = "user://sitzungen_e2e.json"
	DirAccess.remove_absolute(SessionStore.path)
	DirAccess.remove_absolute("user://konten_lokal_e2e/konten.json")


## Fill in the registration fields of the form [param mask].
static func fill(mask: Node, nick: String, email: String) -> void:
	var edits: Dictionary = mask.get("edits")
	(edits["nick"] as LineEdit).text = nick
	(edits["email"] as LineEdit).text = email
	(edits["passwort"] as LineEdit).text = PW
	(edits["bestaetigung"] as LineEdit).text = PW


## Waits until [param node] is gone (300 frames at most).
static func until_gone(node: Variant, tree: SceneTree) -> void:
	for i: int in 300:
		if not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
			return
		await tree.process_frame
