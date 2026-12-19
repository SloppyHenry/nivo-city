class_name MapPublishLink
extends Node
## Talks to a server's admin service the way its web admin does (`docs` of the admin service):
## `POST /api/admin/anmelden` {name, passwort, code} gives the session cookie and the CSRF
## token, `POST /api/admin/karten` takes the bundle, `POST /api/admin/karten/<id>/aktiv`
## makes it the active map. Cookie and CSRF live in memory only; nothing is written to disk.
## Results are {code, body} with code 0 when the service does not answer.

const WAIT_SECONDS := 30.0
const API := "/api/admin"
const COOKIE := "npv_sitzung"

## Transport for tests: `func(method: int, url: String, headers: PackedStringArray,
## body: String) -> Dictionary` returning {code, headers: PackedStringArray, body: String}.
var transport: Callable = Callable()
## Base address of the admin service, e.g. `http://127.0.0.1:24561`.
var base := ""

var _cookie := ""
var _csrf := ""


## true while a session is held.
func logged_in() -> bool:
	return not _cookie.is_empty() and not _csrf.is_empty()


## Logs in as an admin; {code, body}. Keeps cookie and CSRF on success.
func login(admin_name: String, password: String, code: String = "") -> Dictionary:
	_cookie = ""
	_csrf = ""
	var body := JSON.stringify({"name": admin_name, "passwort": password, "code": code})
	var r := await _send(HTTPClient.METHOD_POST, "/anmelden", body)
	if int(r["code"]) == 200:
		_cookie = cookie_of(r["headers"] as PackedStringArray)
		_csrf = str((r["body"] as Dictionary).get("csrf", ""))
	return r


## Uploads [param bundle] ([MapBundle.pack]); {code, body}.
func upload(bundle: Dictionary) -> Dictionary:
	return await _send(HTTPClient.METHOD_POST, "/karten", JSON.stringify(bundle))


## Makes map [param id] the active map (the game server restarts when the admin says so).
func activate(id: String) -> Dictionary:
	return await _send(HTTPClient.METHOD_POST, "/karten/%s/aktiv" % id.uri_encode(), "{}")


## Ends the session at the service and forgets it here.
func logout() -> void:
	if logged_in():
		await _send(HTTPClient.METHOD_POST, "/abmelden", "{}")
	_cookie = ""
	_csrf = ""


## Value of the session cookie from `Set-Cookie` headers; "" if none.
static func cookie_of(headers: PackedStringArray) -> String:
	for h: String in headers:
		if not h.to_lower().begins_with("set-cookie:"):
			continue
		var first := h.substr(h.find(":") + 1).strip_edges().get_slice(";", 0)
		if first.begins_with(COOKIE + "="):
			return first.trim_prefix(COOKIE + "=")
	return ""


func _send(method: int, path: String, body: String) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not _cookie.is_empty():
		headers.append("Cookie: %s=%s" % [COOKIE, _cookie])
	if not _csrf.is_empty():
		headers.append("X-CSRF: " + _csrf)
	var url := base.trim_suffix("/") + API + path
	var raw: Dictionary
	if transport.is_valid():
		raw = transport.call(method, url, headers, body)
	else:
		raw = await _http(method, url, headers, body)
	var parsed: Variant = JSON.parse_string(str(raw.get("body", "")))
	return {
		"code": int(raw.get("code", 0)),
		"headers": raw.get("headers", PackedStringArray()),
		"body": parsed if parsed is Dictionary else {},
	}


func _http(method: int, url: String, headers: PackedStringArray, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = WAIT_SECONDS
	add_child(http)
	if http.request(url, headers, method, body) != OK:
		http.queue_free()
		return {"code": 0, "headers": PackedStringArray(), "body": ""}
	var res: Array = await http.request_completed
	http.queue_free()
	var ok := int(res[0]) == HTTPRequest.RESULT_SUCCESS
	return {
		"code": int(res[1]) if ok else 0,
		"headers": res[2] as PackedStringArray,
		"body": (res[3] as PackedByteArray).get_string_from_utf8(),
	}
