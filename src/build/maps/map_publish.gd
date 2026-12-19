class_name MapPublish
extends RefCounted
## "Veröffentlichen …": checks the map, packs the bundle and reads the admin service's answers.
## Pure logic; [MapPublishDialog] shows it, [MapPublishLink] talks to the service.
## Servers come from "Meine Server" ([FernStore]) plus this machine; per server only the admin
## address and admin name are kept (not secret), the password is asked each time.

## The admin service on this machine (default `NPV_WEB`).
const LOCAL := "http://127.0.0.1:24561"
const LOCAL_NAME := "Dieser Rechner"


## Check and bundle for map folder [param dir] under ID [param id]:
## {blocked, errors, bundle, bytes, needs, text}. [param findings] are [MapCheck] findings.
static func prepare(dir: String, id: String, findings: Array[Dictionary]) -> Dictionary:
	var errors := MapCheck.error_count(findings)
	var out := {"blocked": errors > 0, "errors": errors, "bundle": {}, "bytes": 0, "needs": []}
	if errors > 0:
		out["text"] = "Die Karte hat %d Fehler. Erst beheben, dann veröffentlichen." % errors
		return out
	var bundle := MapBundle.pack(dir, id)
	if bundle.is_empty():
		out["blocked"] = true
		out["text"] = "Die Karte ist nicht gespeichert oder zu groß (höchstens 16 MB)."
		return out
	out["bundle"] = bundle
	out["bytes"] = JSON.stringify(bundle).to_utf8_buffer().size()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(MapData.FILE)))
	if raw is Dictionary:
		out["needs"] = Array((raw as Dictionary).get("braucht", []))
	out["text"] = summary(int(out["bytes"]), out["needs"] as Array)
	return out


## "Bündel 1,2 MB · braucht: profil, rand" (German display).
static func summary(bytes: int, needs: Array) -> String:
	var size := (
		"%.1f MB" % (float(bytes) / 1048576.0)
		if bytes >= 102400
		else "%d KB" % ceili(bytes / 1024.0)
	)
	var need := "keine besonderen Merkmale" if needs.is_empty() else "braucht: " + ", ".join(needs)
	return "Bündel %s · %s" % [size.replace(".", ","), need]


## German text for the admin service's answer [param r] {code, body} to [param step]
## (`anmelden`, `hochladen`, `aktiv`): {ok, text}.
static func answer(step: String, r: Dictionary) -> Dictionary:
	var code := int(r.get("code", 0))
	var body: Dictionary = r.get("body", {})
	var said := str(body.get("text", ""))
	if code == 0:
		return {"ok": false, "text": "Die Server-Verwaltung antwortet nicht."}
	if code == 200:
		match step:
			"anmelden":
				return {"ok": true, "text": "Angemeldet als %s." % str(body.get("name", ""))}
			"hochladen":
				return {
					"ok": true,
					"text": "Angenommen: Karte „%s“ liegt auf dem Server." % body.get("id", "")
				}
			_:
				var restart := (
					" Der Spielserver startet neu." if bool(body.get("neustart", false)) else ""
				)
				return {"ok": true, "text": "Als aktive Karte gesetzt." + restart}
	match code:
		401:
			return {
				"ok": false,
				"text":
				(
					"Anmeldung abgelehnt: "
					+ (said if not said.is_empty() else "Name oder Passwort falsch.")
				)
			}
		403:
			return {"ok": false, "text": "Nicht erlaubt: " + said}
		409:
			return {"ok": false, "text": "Spielserver zu alt: " + said}
		413:
			return {"ok": false, "text": "Abgelehnt: Die Karte ist für den Server zu groß."}
	return {
		"ok": false, "text": "Abgelehnt: " + (said if not said.is_empty() else "Fehler %d" % code)
	}


## Targets: this machine first, then "Meine Server": [{id, name, url, admin}].
static func targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"id": "", "name": LOCAL_NAME, "url": stored_url(""), "admin": stored_admin("")}
	]
	for s: Dictionary in FernStore.servers():
		var title := str(s["name"]) if not str(s["name"]).is_empty() else str(s["code"])
		var id := str(s["id"])
		out.append({"id": id, "name": title, "url": stored_url(id), "admin": stored_admin(id)})
	return out


## Admin address remembered for server [param id] ("" = this machine).
static func stored_url(id: String) -> String:
	var url := FernStore.admin_of(id).get("url", "") as String
	return url if not url.is_empty() else (LOCAL if id.is_empty() else "")


static func stored_admin(id: String) -> String:
	return str(FernStore.admin_of(id).get("name", ""))


## "" if [param url] is usable for a password (HTTPS or home network), else the reason.
static func url_problem(url: String) -> String:
	if not (url.begins_with("http://") or url.begins_with("https://")):
		return "Adresse der Server-Verwaltung fehlt (http://… oder https://…)."
	return ServiceAccountClient.insecure(url)
