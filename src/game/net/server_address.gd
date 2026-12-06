class_name ServerAddress
extends RefCounted
## Address of a server as one types it: `host`, `host:port`, `ws://…`,
## `wss://host[:port][/path]` or a server code, link or server ID
## ([FernAddress]). On the home network without TLS with the configured port; `wss://` goes through
## a reverse proxy (port 443). Codes run end-to-end encrypted (QUIC).

const SECURE_PORT := 443
const LOOPBACK: Array[String] = ["127.0.0.1", "::1", "localhost"]

var host: String = ""
var port: int = 0
var tls: bool = false
## Path from `/`; empty without.
var path: String = ""
## Code or server ID in normal form; empty for address and port.
var fern: String = ""


## [param default_port] applies if none is given, except for `wss://`. null for unusable text.
static func parse(text: String, default_port: int) -> ServerAddress:
	var out := ServerAddress.new()
	var rest := text.strip_edges()
	if FernAddress.is_fern(rest):
		out.fern = FernStore.target(rest)
		out.host = out.fern
		out.tls = true
		return out
	var scheme := rest.get_slice("://", 0).to_lower() if rest.contains("://") else ""
	if not scheme in ["", "ws", "wss"]:
		return null
	out.tls = scheme == "wss"
	rest = rest if scheme.is_empty() else rest.substr(scheme.length() + 3)
	var slash := rest.find("/")
	if slash >= 0:
		out.path = rest.substr(slash).trim_suffix("/")
		rest = rest.left(slash)
	out.port = SECURE_PORT if out.tls else default_port
	if not out._split(rest) or out.host.is_empty() or out.host.contains(" "):
		return null
	return out if out.port > 0 and out.port <= 65535 else null


func url() -> String:
	var name := "[%s]" % host if host.contains(":") else host
	return "%s://%s:%d%s" % ["wss" if tls else "ws", name, port, path]


## Key for [TokenStore].
func key() -> String:
	if not fern.is_empty():
		return "nivo:" + fern
	return TokenStore.server_key(host + path, port)


func is_loopback() -> bool:
	return LOOPBACK.has(host.to_lower())


## This machine or one's own home network ([method is_home_host]).
func is_home() -> bool:
	return is_home_host(host)


## true for this machine and private networks: 10/8, 172.16/12, 192.168/16, 169.254/16,
## 100.64/10 (CGNAT, Tailscale), IPv6 fc00::/7 and fe80::/10, names without a dot and ending in
## `.local`, `.lan`, `.home.arpa`, `.fritz.box`. Passwords may go there without TLS.
static func is_home_host(name: String) -> bool:
	var h := name.to_lower().trim_prefix("[").trim_suffix("]")
	if h in LOOPBACK or h.is_empty():
		return not h.is_empty()
	if h.contains(":"):
		return h.begins_with("fc") or h.begins_with("fd") or h.begins_with("fe80:")
	var parts := h.split(".")
	if parts.size() == 4 and Array(parts).all(func(p: String) -> bool: return p.is_valid_int()):
		var a := parts[0].to_int()
		var b := parts[1].to_int()
		return (
			a == 10
			or a == 127
			or (a == 172 and b >= 16 and b <= 31)
			or (a == 192 and b == 168)
			or (a == 169 and b == 254)
			or (a == 100 and b >= 64 and b <= 127)
		)
	if not h.contains("."):
		return true
	for suffix: String in [".local", ".lan", ".home.arpa", ".fritz.box"]:
		if h.ends_with(suffix):
			return true
	return false


## Splits `host`, `host:port`, `[v6]:port` or a bare IPv6 address.
func _split(text: String) -> bool:
	var number := ""
	if text.begins_with("["):
		var end := text.find("]")
		if end < 0:
			return false
		host = text.substr(1, end - 1)
		var tail := text.substr(end + 1)
		if not tail.is_empty() and not tail.begins_with(":"):
			return false
		number = tail.substr(1)
	elif text.count(":") == 1:
		host = text.get_slice(":", 0)
		number = text.get_slice(":", 1)
	else:
		host = text
		return true
	if number.is_empty():
		return true
	port = number.to_int()
	return number.is_valid_int()
