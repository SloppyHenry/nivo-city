class_name ServiceAccountClient
extends Node
## Accounts at a server's admin service: talks HTTP(S) to the game API
## (`<konten_url>/registrieren`, `/anmelden`, `/bestaetigen`, `/code_neu`, `/vergessen`,
## `/passwort_neu`). Result like [AccountClient]: success without `feld`, otherwise {feld, text}.
## With [member coordinator] the same calls go to the coordinator's central accounts
## (`/konto/anmelden`, `/konto/registrieren`, `/konto/vergessen`, `/konto/zuruecksetzen`);
## the token is valid only for [member target] (`wss://…` or `nivo://join/<id>`, see
## docs/multiplayer/REMOTE_ACCESS.md).

signal finished(result: Dictionary)

const WAIT_SECONDS := 15.0
const INSECURE_TEXT := "Passwörter gehen nur über HTTPS oder im Heimnetz."
const SILENT_TEXT := "Die Server-Verwaltung antwortet nicht."
const LOOPBACK: Array[String] = ["127.0.0.1", "localhost", "[::1]"]
const PATHS: Array[String] = [
	"registrieren", "anmelden", "bestaetigen", "code_neu", "vergessen", "passwort_neu"
]

## Central accounts at the coordinator instead of the server's game API.
var coordinator: bool = false
## Server the token is meant for (only with [member coordinator]).
var target: String = ""

var _http := HTTPRequest.new()
var _base: String = ""
## true while [method fetch_token] waits (a refusal then ends the device login).
var _fetching: bool = false


## "" if [param url] may carry passwords (HTTPS or home network), otherwise the reason.
static func insecure(url: String) -> String:
	if url.begins_with("https://"):
		return ""
	if url.begins_with("http://"):
		var host := url.trim_prefix("http://").get_slice("/", 0)
		host = host.get_slice(":", 0) if not host.begins_with("[") else host.get_slice("]", 0) + "]"
		if host in LOOPBACK or ServerAddress.is_home_host(host):
			return ""
	return INSECURE_TEXT


## Converts an [AccountMessage] request into (path, body) for the game API.
static func request_of(msg: Dictionary) -> Array:
	var stay := bool(msg.get("bleiben", 0))
	if str(msg["typ"]) == AccountMessage.ANMELDEN:
		var body := {"kennung": msg["kennung"], "passwort": msg["passwort"], "bleiben": stay}
		return ["anmelden", body]
	return [
		"registrieren",
		{
			"nick": msg["nick"],
			"email": msg["email"],
			"passwort": msg["passwort"],
			"einladung": str(msg.get("einladung", "")),
			"bleiben": stay,
		}
	]


## (path, body) at the coordinator for a call to the game API; [] = does not exist there.
static func coordinator_call(path: String, body: Dictionary, server: String) -> Array:
	match path:
		"anmelden":
			var b := {"name": body["kennung"], "passwort": body["passwort"], "server": server}
			return ["konto/anmelden", _with_device(b, body)]
		"registrieren":
			var b := {
				"name": body["nick"],
				"email": body["email"],
				"passwort": body["passwort"],
				"datenschutz": bool(body.get("datenschutz", false)),
				"server": server,
			}
			return ["konto/registrieren", _with_device(b, body)]
		"vergessen":
			return ["konto/vergessen", {"name": body["kennung"]}]
		"passwort_neu":
			var b := {"name": body["kennung"], "code": body["code"], "passwort": body["passwort"]}
			return ["konto/zuruecksetzen", b]
		# E-mail confirmation: the "session" is the nick (see [AccountCodeScreen]).
		"bestaetigen":
			return ["konto/bestaetigen", {"name": body["sitzung"], "code": body["code"]}]
		"code_neu":
			return ["konto/bestaetigung_neu", {"name": body["sitzung"]}]
	return []


## "Stay logged in" at the coordinator means: log this device in (see [CentralLogin]).
static func _with_device(b: Dictionary, body: Dictionary) -> Dictionary:
	if bool(body.get("bleiben", false)):
		b["geraet"] = CentralLogin.device_name()
	return b


## Target server (`aud`) of a coordinator token; "" if unreadable.
static func target_of_token(token: String) -> String:
	var part := token.get_slice(".", 0).replace("-", "+").replace("_", "/")
	while part.length() % 4 != 0:
		part += "="
	var data: Variant = JSON.parse_string(Marshalls.base64_to_raw(part).get_string_from_utf8())
	return str((data as Dictionary).get("aud", "")) if data is Dictionary else ""


## Session from a coordinator token: {konto, nick, sitzung, ablauf, bestaetigt}.
## The content (`sub`, `name`, `exp`) is Base64url JSON before the dot; it is verified at the server.
static func login_of_token(token: String) -> Dictionary:
	var part := token.get_slice(".", 0).replace("-", "+").replace("_", "/")
	while part.length() % 4 != 0:
		part += "="
	var data: Variant = JSON.parse_string(Marshalls.base64_to_raw(part).get_string_from_utf8())
	if not data is Dictionary or not (data as Dictionary).has("sub"):
		return {"feld": "", "text": "Antwort des Koordinators nicht lesbar."}
	var d: Dictionary = data
	return {
		"konto": "k%d" % int(d["sub"]),
		"nick": str(d.get("name", "")),
		"sitzung": token,
		"ablauf": int(d.get("exp", 0)),
		"bestaetigt": true,
	}


## Result from HTTP code and response text.
static func result_of(code: int, body: String) -> Dictionary:
	var data: Variant = JSON.parse_string(body)
	var d: Dictionary = data if data is Dictionary else {}
	if code == 200:
		return d
	if d.has("text"):
		var r := {"feld": str(d.get("feld", "")), "text": str(d["text"])}
		if bool(d.get("bestaetigen", false)):
			r["bestaetigen"] = true
		return r
	return {"feld": "", "text": SILENT_TEXT if code == 0 else "Fehler %d" % code}


## "" or the reason why it does not work with [param url].
func open(url: String) -> String:
	_base = url.strip_edges().trim_suffix("/")
	return insecure(_base)


func _ready() -> void:
	_http.timeout = WAIT_SECONDS
	_http.request_completed.connect(_on_completed)
	add_child(_http)


## Sends [param body] to [param path] (one of [constant PATHS]).
func call_api(path: String, body: Dictionary) -> void:
	assert(path in PATHS)
	if coordinator:
		var mapped := coordinator_call(path, body, target)
		if mapped.is_empty():
			finished.emit({"feld": "", "text": "Beim Koordinator nicht nötig."})
			return
		path = str(mapped[0])
		body = mapped[1]
	var headers := PackedStringArray(["Content-Type: application/json"])
	var url := "%s/%s" % [_base, path]
	if _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		finished.emit({"feld": "", "text": SILENT_TEXT})


## Like [method AccountClient.send] for logging in and registering.
func send(msg: Dictionary) -> void:
	var req := request_of(msg)
	if msg.has("datenschutz"):
		req[1]["datenschutz"] = bool(msg["datenschutz"])
	call_api(str(req[0]), req[1])


func _on_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS
	var r := result_of(code if ok else 0, body.get_string_from_utf8())
	if coordinator and r.has("token") and not r.has("feld"):
		var device := str(r.get("geraet_token", ""))
		var unconfirmed := bool(r.get("bestaetigen", false))
		r = login_of_token(str(r["token"]))
		if unconfirmed and not r.has("feld"):
			r["bestaetigen"] = true
		if not device.is_empty() and not r.has("feld"):
			CentralLogin.store(_base, device, r)
	elif coordinator and _fetching and code in [401, 403] and not r.has("bestaetigen"):
		CentralLogin.forget()
	_fetching = false
	finished.emit(r)


## Token for [member target] with the remembered device login [param device] (no password).
func fetch_token(device: String) -> void:
	_fetching = true
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body := JSON.stringify({"geraet_token": device, "server": target})
	var url := "%s/konto/geraet/token" % _base
	if _http.request(url, headers, HTTPClient.METHOD_POST, body) != OK:
		_fetching = false
		finished.emit({"feld": "", "text": SILENT_TEXT})


## Any coordinator call with the device login (pairing code, place); [signal finished] gets
## the response as it is (errors as {feld, text}).
func post_raw(path: String, body: Dictionary) -> void:
	var headers := PackedStringArray(["Content-Type: application/json"])
	var url := "%s/%s" % [_base, path]
	if _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		finished.emit({"feld": "", "text": SILENT_TEXT})


## Ends the device login at the coordinator (fire and forget) and here.
func log_out(device: String) -> void:
	CentralLogin.forget()
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body := JSON.stringify({"geraet_token": device})
	_http.request("%s/konto/geraet/abmelden" % _base, headers, HTTPClient.METHOD_POST, body)
