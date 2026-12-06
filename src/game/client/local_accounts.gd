class_name LocalAccounts
extends RefCounted
## Single-player accounts (built-in server): file under `user://konten_lokal/`,
## save games and figure per account. The first account takes over saves from before accounts existed.

const ROOT := "user://konten_lokal"
const MARK := "uebernommen"

## Root; tests set their own.
static var root: String = ROOT
## Storage from before accounts existed; tests set their own.
static var old_saves: String = SaveGame.ROOT
static var old_avatar: String = AvatarStore.PATH
## Logged-in local account {konto, nick, sitzung, ablauf}; {} = none.
static var current: Dictionary = {}
static var _service: AccountService


static func service() -> AccountService:
	if _service == null or _service.store.path != root.path_join("konten.json"):
		_service = AccountService.new(AccountStore.open(root.path_join("konten.json")))
	return _service


## Takes over a remembered login if it is still valid.
static func resume() -> bool:
	if not current.is_empty():
		return true
	var login := SessionStore.read(SessionStore.LOCAL)
	if login.is_empty() or not service().session_ok(str(login["konto"]), str(login["sitzung"])):
		return false
	sign_in(login)
	return true


static func sign_in(login: Dictionary) -> void:
	current = login
	activate(str(login["konto"]))


## Uses the save games and figure of [param account_id].
static func activate(account_id: String) -> void:
	var own := root.path_join(account_id)
	DirAccess.make_dir_recursive_absolute(own)
	_take_over(own)
	SaveGame.root = own.path_join("spielstaende")
	AvatarStore.path = own.path_join("avatar.json")


## Back to the storage without an account (logout, tests).
static func deactivate() -> void:
	current = {}
	SaveGame.root = SaveGame.ROOT
	AvatarStore.path = AvatarStore.PATH


## One-time: saves and figure from before accounts existed move to the first account.
static func _take_over(own: String) -> void:
	var mark := root.path_join(MARK)
	if FileAccess.file_exists(mark):
		return
	if DirAccess.dir_exists_absolute(old_saves):
		DirAccess.rename_absolute(old_saves, own.path_join("spielstaende"))
	if FileAccess.file_exists(old_avatar):
		DirAccess.rename_absolute(old_avatar, own.path_join("avatar.json"))
	var f := FileAccess.open(mark, FileAccess.WRITE)
	if f != null:
		f.store_string(own.get_file())
