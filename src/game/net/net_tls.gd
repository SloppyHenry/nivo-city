class_name NetTls
extends RefCounted
## TLS for the network transport. On the internet a reverse proxy terminates TLS with a valid
## certificate; the guest verifies against the system certificates. The server's own TLS
## (`--tls`) is only for tests on the same machine: it uses `server.crt` and
## `server.key` from [member dir] and creates them self-signed if they are missing.

const CERT := "server.crt"
const KEY := "server.key"
## Name in the self-signed certificate; the guest verifies against it instead of the address.
const COMMON_NAME := "nivo-city"
const KEY_BITS := 2048
const NOT_BEFORE := "20260101000000"
const NOT_AFTER := "20461231235959"

## Folder with certificate and key; tests set their own.
static var dir: String = "user://tls"


## Options for the server; null if no pair can be loaded or created.
static func server_options() -> TLSOptions:
	var cert_path := dir.path_join(CERT)
	var key_path := dir.path_join(KEY)
	if not FileAccess.file_exists(cert_path) or not FileAccess.file_exists(key_path):
		if not _generate(cert_path, key_path):
			return null
	var cert := X509Certificate.new()
	var key := CryptoKey.new()
	if cert.load(cert_path) != OK or key.load(key_path) != OK:
		return null
	return TLSOptions.server(key, cert)


## The guest only trusts the self-signed certificate on the same machine.
static func client_options(to: ServerAddress) -> TLSOptions:
	if not to.is_loopback():
		return TLSOptions.client()
	var cert := X509Certificate.new()
	var path := dir.path_join(CERT)
	if FileAccess.file_exists(path) and cert.load(path) == OK:
		return TLSOptions.client(cert, COMMON_NAME)
	return TLSOptions.client()


static func _generate(cert_path: String, key_path: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(KEY_BITS)
	var cert := crypto.generate_self_signed_certificate(
		key, "CN=%s" % COMMON_NAME, NOT_BEFORE, NOT_AFTER
	)
	return cert != null and key.save(key_path) == OK and cert.save(cert_path) == OK
