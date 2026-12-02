class_name NetTls
extends RefCounted
## TLS für den Netzweg. Im Internet beendet ein Reverse-Proxy TLS mit einem gültigen
## Zertifikat; der Gast prüft gegen die Zertifikate des Systems. Das eigene TLS des Servers
## (`--tls`) ist nur für Tests auf demselben Rechner: Er nutzt `server.crt` und
## `server.key` aus [member dir] und erzeugt sie selbstsigniert, wenn sie fehlen.

const CERT := "server.crt"
const KEY := "server.key"
## Name im selbstsignierten Zertifikat; der Gast prüft gegen ihn statt gegen die Adresse.
const COMMON_NAME := "neonpixel"
const KEY_BITS := 2048
const NOT_BEFORE := "20260101000000"
const NOT_AFTER := "20461231235959"

## Ordner mit Zertifikat und Schlüssel; Tests setzen einen eigenen.
static var dir: String = "user://tls"


## Optionen für den Server; null, wenn sich kein Paar laden oder erzeugen lässt.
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


## Dem selbstsignierten Zertifikat traut der Gast nur auf demselben Rechner.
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
