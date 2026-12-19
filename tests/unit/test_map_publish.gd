extends "res://tests/test_case.gd"
## "Veröffentlichen": the check blocks on errors, the bundle summary, the way through the admin
## service (login, upload, activate) against a mocked service, and the German answers.

const STORE := "user://test_fern_veroeffentlichen.json"
const DIR := "user://test_veroeffentlichen/karte"

var _calls: Array = []


func before_each() -> void:
	super.before_each()
	FernStore.path = STORE
	_calls.clear()
	DirAccess.make_dir_recursive_absolute(DIR)
	MapStore.save_map(MapStore.load_map(MapSource.NEONTAL_DIR), DIR)


func after_each() -> void:
	DirAccess.remove_absolute(STORE)
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)
	DirAccess.remove_absolute(DIR.get_base_dir())
	FernStore.path = FernStore.PATH
	super.after_each()


## Mocked admin service: login gives cookie and CSRF, upload answers [param upload_code].
func _service(upload_code: int, text: String = "") -> Callable:
	return func(method: int, url: String, headers: PackedStringArray, body: String) -> Dictionary:
		_calls.append({"method": method, "url": url, "headers": headers, "body": body})
		if url.ends_with("/anmelden"):
			var cookie := PackedStringArray(["Set-Cookie: npv_sitzung=abc123; Path=/; HttpOnly"])
			return {
				"code": 200,
				"headers": cookie,
				"body": JSON.stringify({"name": "admin", "csrf": "c5"})
			}
		if url.ends_with("/karten"):
			var answer := (
				{"ok": true, "id": "karte"} if upload_code == 200 else {"feld": "", "text": text}
			)
			return {
				"code": upload_code, "headers": PackedStringArray(), "body": JSON.stringify(answer)
			}
		return {
			"code": 200,
			"headers": PackedStringArray(),
			"body": JSON.stringify({"ok": true, "neustart": true})
		}


func test_errors_block_and_ok_shows_size_and_features() -> void:
	var bad: Array[Dictionary] = [
		{"id": "x", "severity": &"fehler", "text": "", "where": Vector2.ZERO}
	]
	var p := MapPublish.prepare(DIR, "karte", bad)
	assert_true(p["blocked"])
	assert_true(str(p["text"]).contains("1 Fehler"))
	var good: Array[Dictionary] = []
	p = MapPublish.prepare(DIR, "karte", good)
	assert_false(p["blocked"], str(p["text"]))
	assert_true(int(p["bytes"]) > 0)
	assert_true(str(p["text"]).begins_with("Bündel "), str(p["text"]))


func test_login_upload_and_activate_through_the_service() -> void:
	var link := MapPublishLink.new()
	link.transport = _service(200)
	link.base = "http://127.0.0.1:24561"
	var r: Dictionary = await link.login("admin", "geheim")
	assert_true(MapPublish.answer("anmelden", r)["ok"])
	assert_true(link.logged_in())
	var bundle := MapBundle.pack(DIR, "karte")
	var u: Dictionary = await link.upload(bundle)
	assert_eq(
		MapPublish.answer("hochladen", u)["text"], "Angenommen: Karte „karte“ liegt auf dem Server."
	)
	var sent: Dictionary = _calls[1]
	assert_eq(sent["url"], "http://127.0.0.1:24561/api/admin/karten")
	assert_true((sent["headers"] as PackedStringArray).has("Cookie: npv_sitzung=abc123"))
	assert_true((sent["headers"] as PackedStringArray).has("X-CSRF: c5"))
	assert_eq((JSON.parse_string(sent["body"]) as Dictionary)["format"], MapBundle.FORMAT)
	var a: Dictionary = await link.activate("karte")
	assert_eq(
		MapPublish.answer("aktiv", a)["text"],
		"Als aktive Karte gesetzt. Der Spielserver startet neu."
	)
	link.free()


func test_refusals_in_german() -> void:
	var old := "Die Karte braucht rand; das kann der laufende Spielserver noch nicht."
	assert_eq(
		MapPublish.answer("hochladen", {"code": 409, "body": {"text": old}})["text"],
		"Spielserver zu alt: " + old
	)
	var bad := MapPublish.answer("hochladen", {"code": 400, "body": {"text": "karte.json fehlt"}})
	assert_eq(bad["text"], "Abgelehnt: karte.json fehlt")
	assert_false(MapPublish.answer("anmelden", {"code": 401, "body": {}})["ok"])
	assert_eq(
		MapPublish.answer("hochladen", {"code": 0})["text"],
		"Die Server-Verwaltung antwortet nicht."
	)


func test_only_address_and_name_are_kept() -> void:
	FernStore.remember_admin("", "http://192.168.1.7:24561", "admin")
	assert_eq(MapPublish.targets()[0]["url"], "http://192.168.1.7:24561")
	assert_eq(MapPublish.targets()[0]["admin"], "admin")
	var raw := FileAccess.get_file_as_string(STORE)
	assert_false(raw.contains("geheim"), "nie ein Passwort in der Datei")
	assert_eq(
		MapPublish.url_problem("http://example.com:24561"), ServiceAccountClient.INSECURE_TEXT
	)
	assert_eq(MapPublish.url_problem("https://example.com"), "")


func test_cookie_of_headers() -> void:
	var h := PackedStringArray(["Content-Type: x", "set-cookie: npv_sitzung=t0k; Path=/"])
	assert_eq(MapPublishLink.cookie_of(h), "t0k")
	assert_eq(MapPublishLink.cookie_of(PackedStringArray()), "")
