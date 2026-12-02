class_name LocalAccounts
extends RefCounted
## Konten des Einzelspielers (eingebauter Server): Datei unter `user://konten_lokal/`,
## Spielstände und Figur je Konto. Das erste Konto übernimmt die Stände von vor G1d.

const ROOT := "user://konten_lokal"
const MARK := "uebernommen"

## Wurzel; Tests setzen eine eigene.
static var root: String = ROOT
## Ablage von vor G1d; Tests setzen eigene.
static var old_saves: String = SaveGame.ROOT
static var old_avatar: String = AvatarStore.PATH
## Angemeldetes lokales Konto {konto, nick, sitzung, ablauf}; {} = keins.
static var current: Dictionary = {}
static var _service: AccountService


static func service() -> AccountService:
	if _service == null or _service.store.path != root.path_join("konten.json"):
		_service = AccountService.new(AccountStore.open(root.path_join("konten.json")))
	return _service


## Gemerkte Anmeldung übernehmen, wenn sie noch gilt.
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


## Spielstände und Figur von [param account_id] verwenden.
static func activate(account_id: String) -> void:
	var own := root.path_join(account_id)
	DirAccess.make_dir_recursive_absolute(own)
	_take_over(own)
	SaveGame.root = own.path_join("spielstaende")
	AvatarStore.path = own.path_join("avatar.json")


## Zurück auf die Ablage ohne Konto (Abmelden, Tests).
static func deactivate() -> void:
	current = {}
	SaveGame.root = SaveGame.ROOT
	AvatarStore.path = AvatarStore.PATH


## Einmalig: Stände und Figur von vor G1d wandern zum ersten Konto.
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
