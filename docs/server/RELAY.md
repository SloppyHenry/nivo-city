# Eigene Server ohne Portfreigabe: Server-ID, Hole Punching, Relay (Konzept)

Stand 2026-12-04. **Schritte 2–6 sind gebaut (siehe §11)**, Messen (§9.1) und die Probe unter echten Netzen (§9.7) fehlen noch. Gehört zu Serverliste (`SERVERLISTE.md`), Anmeldung (`ANMELDUNG.md`) und Verwaltung (`SERVER_VERWALTUNG.md`).

## 1. Ziel und Entscheidungen

Wer einen Server selbst betreibt, soll **keine Ports öffnen, keine Domain und kein Zertifikat** brauchen. Viele Anschlüsse haben keine eigene öffentliche IPv4 mehr (DS-Lite, CGNAT).

Entschieden (2026-12-04):
- Jeder Server hat eine **Server-ID**. Der Betreiber gibt sie an Freunde weiter, und die verbinden sich darüber. Eine Adresse oder einen Port muss niemand kennen.
- Der Betreiber kann ein **Serverpasswort** setzen. Nur wer es kennt, kommt auf den Server.
- Der **Koordinator vermittelt nur den Handschlag**: Er löst die ID auf und tauscht die Adressen von Spieler und Server aus. Danach verbinden sich beide **direkt** (Hole Punching). Der Spielverkehr läuft nicht über den Koordinator.
- Der Koordinator liegt auf **nivo-game.de**, nicht mehr auf nahero.de.
- Das gilt auch für **Listen-Server** (Mehrspieler → Hosten im Spiel selbst, ohne Verwaltungsdienst): Sie bekommen ebenfalls eine ID und ein optionales Passwort (Abschnitt 4a).
- Bisherige Wege bleiben: Heimnetz, „Direkt verbinden“ mit Adresse und Port, eigene Domain mit Caddy (`SERVER.md` §3–4).

Alles Weitere ist **Vorschlag**.

### 1.1 Grenze des Hole Punchings: Relay als Rückfall

Eine direkte Verbindung gelingt nicht immer. Wenn **beide** Seiten hinter strengem NAT sitzen (symmetrisches NAT, manche CGNATs der Mobilfunker, Firmen- und Uni-Netze mit UDP-Sperre), scheitert sie. Erfahrungswerte von Tailscale, Syncthing und libp2p: Bei **etwa 80–90 % der Paare** klappt es direkt.

Ohne Rückfall könnte jeder zehnte Spieler einen Server nicht betreten. Deshalb: Der Koordinator betreibt zusätzlich ein **Relay**, das nur einspringt, wenn die direkte Verbindung scheitert. Es reicht verschlüsselte Bytes durch und kann nichts lesen (Abschnitt 5). Die Last am Relay sinkt damit auf etwa ein Zehntel gegenüber reinem Relay-Betrieb.

## 2. Technik: iroh

Vorschlag: **[iroh](https://iroh.computer)** (Rust, MIT/Apache) für Server und Spiel. iroh bringt genau diese Bausteine mit:
- Knoten-ID = Ed25519-Public-Key
- QUIC über UDP, mit TLS 1.3 an die ID gebunden: Ende-zu-Ende verschlüsselt, ein falscher Server kann sich nicht ausgeben
- Hole Punching mit Wechsel vom Relay auf direkt, sobald es gelingt, ohne Abbruch der Verbindung
- eigenes Relay (`iroh-relay`), selbst betreibbar auf nivo-game.de
- Adressauflösung austauschbar: Statt des iroh-eigenen Dienstes übernimmt der Koordinator die Zuordnung ID → Adressen

Warum nicht WebRTC: WebRTC kann das auch (ICE, STUN, TURN), braucht in Godot aber die Erweiterung `webrtc-native` und auf Serverseite einen eigenen TURN-Dienst (coturn). Zudem müsste der Spielserver auf `WebRTCMultiplayerPeer` umgebaut werden. iroh passt besser zur vorhandenen Rust-GDExtension und zum Rust-Verwaltungsdienst.

**Ausnahme zum ADR:** `ADR_RUST_GDEXTENSION.md` hält Netzwerk in GDScript. Für den Transport gilt künftig eine Ausnahme: Die Protokolllogik (Nachrichten, `game_message.gd` usw.) bleibt in GDScript, nur die Leitung kommt aus Rust.

### 2.1 Der Spielserver bleibt, wie er ist

```
Spiel (Godot)                                                Rechner des Betreibers
 NetLink ── IrohLink (GDExtension) ══ QUIC direkt ══▶ Verwaltungsdienst (iroh) ──ws──▶ Spielserver :24560
                 │                    (oder übers Relay)              └──http──▶ /konto
                 └── fragt ──▶ Koordinator nivo-game.de (ID → Adressen, Handschlag)
```

- Beim Betreiber nimmt der **Verwaltungsdienst** die iroh-Verbindungen an und reicht jeden QUIC-Strom lokal an den Spielserver (`127.0.0.1:24560`, WebSocket wie heute) oder an die Spiel-API `/konto` weiter. Am Spielserver selbst ändert sich nichts.
- Im Spiel ist **`IrohLink`** eine neue Klasse in der Rust-GDExtension. Sie bietet dieselbe Schnittstelle wie `NetLink` (Textnachrichten senden und empfangen, Zustand, Schluss) und wird in `game_link.gd` je nach Adressform gewählt.
- Ein QUIC-Strom pro Spieler, Nachrichten mit Längenpräfix. WebSocket entfällt auf dieser Strecke.

## 3. Server-ID und Einladung

- Beim ersten Start erzeugt der Verwaltungsdienst das **Ed25519-Schlüsselpaar** (iroh `SecretKey`). Es liegt verschlüsselt mit `NPV_SCHLUESSEL` und muss mitgesichert werden (`SERVER.md` §6). Neuer Schlüssel heißt neue ID, alle Einladungen werden dann ungültig.
- **Volle ID:** der Public Key, 52 Zeichen Base32. Sie ist sicher, weil das Spiel sie beim Verbinden prüft, aber zum Weitersagen zu lang.
- **Einladungscode:** kurz und abtippbar, z. B. `NIVO-7K3Q-M9XA` (8 Zeichen aus einem Alphabet ohne 0/O/1/I/L, etwa 40 Bit). Der Koordinator vergibt ihn und ordnet ihn der vollen ID zu. Der Betreiber kann ihn in `/admin` neu würfeln, dann ist der alte ungültig.
- **Einladungslink:** `nivo://join/NIVO-7K3Q-M9XA` öffnet das Spiel direkt (Protokoll beim Installer registrieren). Er kann auch die volle ID tragen: `nivo://join/<volle-id>`.
- Im Spiel gibt es unter „Mehrspieler → Direkt verbinden“ ein Feld, das Code, Link, volle ID oder klassische Adresse annimmt. „Meine Server“ speichert die **volle ID**: Ab dem zweiten Besuch ist der Code egal, und ein umgebogener Code kann nicht auf einen fremden Server führen.
- In `/admin` steht oben „Freunde einladen“ mit Code, Link, QR-Code und Knopf zum Kopieren.

**Sicherheit des Codes:** Der Code ist nur ein Verweis. Ein Angreifer, der Codes durchprobiert, findet Server, kommt aber nicht ohne Passwort hinein. Der Koordinator begrenzt Auflösungen pro IP (Vorschlag: 30 pro Minute, 300 pro Tag).

## 4. Serverpasswort

Getrennt von den Spielerkonten. Es regelt, **wer den Server überhaupt betreten darf**. Konten (Name, Token, Passwort je Spieler) bleiben wie in `ANMELDUNG.md`.

- In `/admin` unter „Zugang“: Serverpasswort an/aus, setzen, ändern. Gespeichert als Argon2id-Hash wie die Kontopasswörter.
- **Prüfung beim Server, nie beim Koordinator.** Der Koordinator erfährt weder Passwort noch Hash. Er weiß nur, ob eines gesetzt ist (für das Schloss in der Liste).
- Ablauf: QUIC-Verbindung steht (verschlüsselt, Server-ID geprüft) → erster Strom ist `{"typ":"zugang","passwort":"…"}` → der Verwaltungsdienst prüft und antwortet mit `ok` oder `falsch`. Erst nach `ok` reicht er Ströme an den Spielserver weiter. Das Passwort reist also nur verschlüsselt, und nur zu dem Server, dessen ID das Spiel kennt.
- Schutz gegen Raten: 5 Fehlversuche pro iroh-Knoten bzw. IP, dann 10 min Sperre. Fehlversuche stehen im Log der Verwaltung.
- Bequemlichkeit: Nach dem ersten Erfolg vergibt der Server ein **Zugangstoken** (zufällig, 30 Tage), das das Spiel je Server-ID speichert. Ändert der Betreiber das Passwort, verfallen alle Zugangstoken (Knopf „alle hinauswerfen“ gleich mit).
- Variante für später: Einladungslink mit eingebettetem Einmal-Zugang (`nivo://join/<code>#<token>`), der das Passwort überspringt.

## 4a. Listen-Server (Hosten im Spiel)

Für „Freunde einladen“ ist das vermutlich der häufigste Fall: Jemand startet das Spiel, klickt auf Hosten und schickt den Code. Ein Verwaltungsdienst läuft dabei nicht, also übernimmt das Spiel dessen Teil selbst.

- **Annahmeseite im Spiel:** Die GDExtension bekommt neben `IrohLink` einen **`IrohServer`**. Er nimmt iroh-Verbindungen an und meldet jede fertige Verbindung wie `NetServer` als Link (`net_server.gd` meldet heute `NetLink`). Die Spiellogik des Hosts sieht beide Arten gleich. Der Host selbst spielt weiter über `local_link.gd`.
- **Schlüssel und Code:** Das Schlüsselpaar liegt **je Welt** in `user://server/<welt>/iroh.key`. Wer dieselbe Welt wieder hostet, hat dieselbe ID und denselben Code, und Freunde finden ihn über „Meine Server“ wieder. Der Code wird beim ersten Hosten beim Koordinator geholt. Im Hosten-Dialog gibt es „Code neu würfeln“.
- **Anmeldung beim Koordinator:** Das Spiel meldet ID und Adressen wie der Verwaltungsdienst (Abschnitt 5, Schritt 1), solange gehostet wird. Beim Beenden meldet es sich ab, sonst verschwindet der Eintrag nach 2 min ohne Erneuerung.
- **Hosten-Dialog:** Weltname, Höchstzahl, **Serverpasswort** (optional, Feld mit Anzeigen-Knopf), „In öffentlicher Liste zeigen“ (Standard: aus). Nach dem Start eine Leiste mit Code, „Kopieren“, „Link kopieren“ und Verbindungsart der Gäste (direkt/Relay).
- **Passwort:** Prüfung wie in Abschnitt 4, aber im Spiel des Hosts (Argon2id in Rust, Fehlversuch-Sperre, Zugangstoken in `welt.json`). Das Passwort gilt je Welt und bleibt bis zur Änderung gespeichert (nur als Hash).
- **Konten:** Listen-Server nutzen weiter die lokalen Spielernamen mit Token (`SERVER.md` §5). Zentrale Konten bleiben dem Verwaltungsdienst vorbehalten.
- **Firewall-Abfrage:** Windows und macOS fragen beim ersten Hosten, ob das Spiel eingehende Verbindungen annehmen darf. Für Hole Punching reicht meist ausgehendes UDP; wer ablehnt, landet eher auf dem Relay. Im Dialog vorher kurz erklären.
- **Upload des Hosts:** Hier besonders knapp, weil der Host nebenbei selbst spielt und oft im WLAN hängt. Vorschlag: Standard-Höchstzahl beim Hosten 8 statt 16, mit Warnung bei mehr.

## 5. Ablauf einer Verbindung

1. **Server meldet sich an:** Der Verwaltungsdienst hält eine Verbindung zum Koordinator (`wss://nivo-game.de/v1/server`, signierte Herausforderung wie in iroh üblich) und meldet seine Adressen: die lokalen, die vom Relay beobachtete öffentliche IPv4 und Port sowie die IPv6. Er erneuert sie alle 60 s und bei Änderung. Außerdem hält er eine Verbindung zu seinem **Heim-Relay** (`relay.nivo-game.de`), über das er erreichbar ist.
2. **Spieler löst auf:** Das Spiel fragt `GET https://nivo-game.de/v1/aufloesen/NIVO-7K3Q-M9XA` und erhält volle ID, Relay-URL, aktuelle Adressen, Servername, Spielversion, „Passwort nötig“ und online/offline.
3. **Handschlag:** Das Spiel verbindet sich mit iroh zur ID. iroh beginnt über das Relay (sofort verfügbar) und versucht parallel per UDP direkt zu den gemeldeten Adressen. Beide Seiten senden sich gleichzeitig Pakete, das öffnet die NATs. Gelingt das, wechselt die Verbindung innerhalb von 1–3 s auf direkt.
4. **Zugang:** Serverpasswort oder Zugangstoken (Abschnitt 4).
5. **Spiel:** Anmeldung mit Konto wie heute (`ANMELDUNG.md`), danach Spielverkehr.

Der Koordinator sieht dabei: wer welche ID auflöst (IP, Zeit), die Adressen der Server. Bei Verbindungen über das Relay sieht er zusätzlich Datenmengen, aber keine Inhalte (QUIC/TLS Ende-zu-Ende).

Das Spiel zeigt im Mehrspieler-Menü und in der Netzanzeige, ob die Verbindung **direkt** oder **über Relay** läuft, plus Ping.

## 6. Datenmenge

| Was | Menge | Quelle |
|---|---|---|
| Spielverkehr je Spieler, 2 Spieler | ≈ 1,0 kB/s hoch, ≈ 1,2 kB/s runter | gemessen, `FORTSCHRITT.md` |
| je Spieler bei 16 Gästen | bis ≈ 10 kB/s (geschätzt: `mitspieler` immer als volle Liste) | `OFFENE_PUNKTE.md` |
| voller Server | 2–3 Mbit/s **beim Betreiber** im Upload | geschätzt |
| Relay | nur die ≈ 10–20 % Verbindungen ohne Direktweg | Erfahrungswert |

Neu dabei: Die Last liegt jetzt beim **Upload des Betreibers**. 2–3 Mbit/s schaffen die meisten Anschlüsse, langsames DSL mit 1–2 Mbit/s Upload aber nicht. Der Lasttest mit 16 Bots und ein Delta- oder Umkreis-Update für `mitspieler` sind deshalb vor der Freigabe Pflicht. `/admin` sollte den gemessenen Upload anzeigen und vor einer zu hohen Höchstzahl warnen.

## 7. Sicherheit und Datenschutz

- **Ende-zu-Ende:** QUIC mit TLS, an die Server-ID gebunden. Weder Koordinator noch Relay lesen Passwörter oder Spielinhalte.
- **IP-Adressen:** Bei direkter Verbindung sehen sich Spieler und Server gegenseitig die IP, wie heute auch. Das gehört als Hinweis ins Spiel („Der Betreiber sieht deine IP-Adresse“). Wer das nicht will, wählt „immer über Relay“ (Einstellung im Spiel, Vorschlag).
- **Missbrauch des Relays:** nur zu angemeldeten Server-IDs; Grenzen je Server (Vorschlag: 2 MB/s, Spitze 4 MB/s) und je Spieler-IP.
- **Sperren:** Der Koordinator kann Server-IDs sperren. Dann löst er sie nicht mehr auf und das Relay leitet nicht mehr weiter. Eine direkt bekannte Adresse kann er nicht sperren (wie heute bei eigenen Domains).
- **Protokoll und Löschfristen:** Auflösungen und Relay-Verkehr nur zusammengefasst je Server-ID und Stunde. Spieler-IPs gehasht, höchstens 7 Tage. Datenschutzhinweis auf nivo-game.de.
- **Öffentliche Liste bleibt freiwillig:** Ein Server mit ID ist über seinen Code erreichbar, erscheint aber nur in der Liste, wenn der Betreiber das einschaltet (Standard: aus, wie bisher).

## 8. Betrieb auf nivo-game.de

- Dienste: Koordinator (Liste, Konten, **Auflösung, Code-Vergabe**) und `iroh-relay` als zwei Container.
- Domains: `nivo-game.de` (Koordinator), `relay.nivo-game.de` (Relay, TLS auf 443, dazu UDP 7842 für die QUIC-Adressermittlung, QAD).
- **Übergang auf nahero.de (Stand 2026-12-04):** `nivo-game.de` zeigt per DNS vorläufig auf nahero.de. Dort belegt Pangolin 80/443 und macht TLS für beide Namen. Das Relay läuft dann **ohne eigenes TLS** nur mit HTTP auf Port 24573 (`relay.toml`). Pangolin reicht `https://relay.nivo-game.de` samt WebSocket-Upgrade dorthin weiter, Clients und Server bleiben bei der Relay-URL `https://relay.nivo-game.de`. Einrichtung: `nivo-city-coordinator/deploy/HTTPS.md`, Abschnitt „Übergang: nahero.de mit Pangolin“.
  - **Lokal belegt** (iroh-relay 1.6.0, iroh 1.6):
    - Vor dem Relay saß ein TLS-beendender Proxy mit dem Zertifikat einer Test-CA. Zwei iroh-Endpunkte erreichten sich nur über `https://localhost:8443`, ohne IP-Wege, und tauschten Daten aus; den Clients war nur die Test-CA bekannt. Mit fremder CA kamen sie nicht online, das Zertifikat wird also wirklich geprüft.
    - `/ping` antwortet 200, `/generate_204` antwortet 204.
    - QAD ohne eigenes HTTPS geht: `[tls]` mit `cert_mode = "Reloading"` und `dangerous_http_only = true` (`relay-qad.toml`). Der Client bekam seine Adresse über UDP 7842, das Zertifikat wurde dabei gegen die CA geprüft.
  - **Nur angenommen, nicht geprüft:**
    - Pangolin/Traefik reicht die WebSocket-Verbindung durch. Getestet war ein Byte-Proxy nach dem TLS-Ende, nicht Traefik; Traefik kann WebSockets ohne Zusatzregel.
    - Wie Traefik im Container die Dienste auf dem Host erreicht (`127.0.0.1` gilt dort nur bei Host-Netz). In HTTPS.md stehen dafür zwei Varianten.
  - **Ohne QAD** (Standard im Übergang, weil iroh-relay dafür ein Zertifikat für `relay.nivo-game.de` braucht und das von Pangolin bei Pangolin bleibt): Öffentliche Adressen kennen Spiel und Verwaltungsdienst dann nur über UPnP/PCP/NAT-PMP. Hole Punching hinter NAT klappt seltener, mehr Verkehr läuft übers Relay. Das Relay selbst funktioniert. Mit eigenem Zertifikat (z. B. Let's Encrypt per DNS-01) kommt QAD per `RELAY_KONFIG=relay-qad.toml` und offenem UDP 7842 dazu.
  - Eigener Rechner später: `relay-eigen.toml` mit Let's Encrypt auf 80/443 (`docker-compose.relay-eigen.yml`).
- Rechner: wenig CPU und RAM, Bandbreite für den Relay-Anteil. Später weitere Relays in anderen Regionen möglich, iroh wählt das nächste.
- Neue Standardwerte im Setup: `NPV_KOORDINATOR_URL=https://nivo-game.de`. Die Vorgabe `http://nahero.de:24570` in `deploy/setup.sh` und im Verwaltungsdienst entfällt. Das Setup fragt nicht mehr nach Domain und Ports, sondern zeigt am Ende den Einladungscode.

## 9. Schritte

1. **Messen:** Lasttest mit 16 Bots, Upload je Server festhalten. `mitspieler` als Delta oder mit Umkreis.
2. **Identität und Code:** Schlüssel im Verwaltungsdienst, Anmeldung beim Koordinator, Code-Vergabe und Auflösung, Anzeige in `/admin`.
3. **Serverpasswort:** in `/admin`, Prüfung im Verwaltungsdienst, Zugangstoken.
4. **iroh beim Server:** Verwaltungsdienst nimmt Verbindungen an und reicht sie an Spielserver und `/konto` durch. `iroh-relay` auf nivo-game.de in der Testumgebung.
5. **iroh im Spiel:** `IrohLink` in der GDExtension für alle Zielplattformen (Windows, macOS, Linux, prüfen: arm64). Adressform und Eingabefeld, „Meine Server“ je ID, Anzeige direkt/Relay.
6. **Listen-Server:** `IrohServer` in der GDExtension, Anmeldung beim Koordinator aus dem Spiel, Hosten-Dialog mit Passwort und Code-Leiste, Schlüssel je Welt.
7. **Probe unter echten Bedingungen:** Mobilfunk-Hotspot (CGNAT), DS-Lite, Fritzbox mit IPv4, Uni/Firmen-WLAN. Quote direkt/Relay messen.
8. **Freigabe:** Standardwerte im Setup umstellen, Einladungslink im Installer registrieren, Datenschutzhinweis.

## 10. Offen

1. Ersetzt der Server-Schlüssel `NPV_KOORDINATOR_KID`/`_SCHLUESSEL` für die zentralen Konten, oder bleiben das getrennte Schlüssel?
2. Läuft nivo-game.de auf einem eigenen Rechner oder neben nahero.de? Auf nahero.de sind 80/443 durch Pangolin belegt.
3. Grenzwerte für Relay-Bandbreite und Code-Auflösung nach Schritt 1 und 6 festlegen.
4. Einmal-Einladungslinks (Abschnitt 4, Variante) gleich mit bauen oder später?

## 11. Umsetzung (2026-12-04)

Gebaut mit **iroh 1.6** (Spiel, Verwaltungsdienst, `iroh-relay` im Koordinator-Repo).

| Teil | Wo |
|---|---|
| Koordinator: Herausforderung, Anmeldung, Codes, Auflösung, Bremsen, Sperren, Relay-Zugang | `nivo-city-coordinator/liste/src/vermittlung.rs`, `v1.rs` |
| Relay-Container | `nivo-city-coordinator/deploy/Dockerfile.relay`, `relay.toml` (hinter Proxy), `relay-qad.toml`, `relay-eigen.toml`, Profil `relay` in `docker-compose.yml`, `docker-compose.pangolin.yml`, `docker-compose.relay-eigen.yml` |
| Terminal-Dashboard Reiter „3 Server-IDs“ | `nivo-city-coordinator/liste/src/bin/dashboard/ids.rs` |
| Web-Dashboard (Passwort + TOTP, nur über SSH-Tunnel), Reiter „Server-IDs“ | `nivo-city-coordinator/liste/src/betrieb/`, `liste/web/betrieb/`, Doku `docs/WEB_DASHBOARD.md` |
| Konto-Tokens für `nivo://join/<id>` | `nivo-city-coordinator/liste/src/konten.rs` (`ziel`) |
| Echte Gast-IP für den Spielserver | `verwaltung/src/fern/annahme.rs` (`spiel_url`), Spiel `src/game/net/fern_origin.gd` |
| Verwaltungsdienst: Schlüssel, Endpoint, Zugang, Anmeldung | `nivo-city-server/verwaltung/src/fern/` |
| `/admin` → „Freunde einladen“ (Code, Link, QR, neu würfeln, Zugang, Verbindungen) | `verwaltung/src/web/admin_fern.rs`, `web/js/seiten/freunde.js` |
| GDExtension `IrohLink`, `IrohServer` | `native/rust/src/iroh_link.rs`, `iroh_server.rs`, `native/rust/src/fern/` |
| Spiel: Adressform, Wahl, „Meine Server“ je ID, Zugangsdialog, Hosten | `src/game/net/fern_address.gd`, `net_dial.gd`, `iroh_game_link.gd`, `src/game/client/fern_store.gd`, `src/game/server/fern_host.gd`, `src/ui/menu/access_dialog.gd`, `host_dialog.gd`, `my_servers.gd`, `src/ui/hud/fern_bar.gd` |

**Leitungsprotokoll** (`fern/rahmen.rs`, gleich in Spiel und Verwaltung): ALPN `nivo-city/1`. Rahmen = 4 Byte Länge (Big Endian) + UTF-8, höchstens 256 KiB. Erster Strom `{"typ":"zugang","passwort","token"}` → `{"ok":true,"token"}` oder `{"ok":false,"grund":"passwort|falsch|gesperrt","text"}`. Danach je Strom ein Kopf: `{"typ":"spiel"}` (Spielnachrichten wie über WebSocket) oder `{"typ":"konto","methode","pfad":"/api/spiel/…","body"}` → `{"status","body"}` (nur Verwaltungsdienst).

**Abweichungen vom Konzept**
- iroh zeigt IDs als 64 Zeichen Hex. Wir zeigen und speichern sie als **52 Zeichen Base32** (klein). Beide Formen werden angenommen.
- Der Server meldet sich per HTTP an (`POST /v1/server/anmelden` alle 60 s, Herausforderung vorher), nicht über eine dauerhafte `wss://…/v1/server`-Verbindung.
- Den Wechsel Relay → direkt und das Hole Punching macht iroh selbst. Die eigenen Adressen kommen aus `Endpoint::addr()` und gehen an den Koordinator. iroh-eigene Dienste (n0-DNS, n0-Relays) sind aus (`presets::Minimal`).
- iroh-relay 1.6: QUIC-Adressermittlung auf **UDP 7842**. Die Zugangsprüfung läuft über `access.http` → `POST /v1/relay/zugang` (Kopf `X-Iroh-Endpoint-Id`).
- Listen-Server: Der Zugang (Hash, Token-Hashes) liegt in `user://server/<welt>/zugang.json` statt in `welt.json`. Der Schlüssel liegt unverschlüsselt in `iroh.key` daneben.
- Zentrale Konten über den Fernzugang: Der Koordinator nimmt bei `POST /konto/anmelden` und `/konto/registrieren` als `server` auch `nivo://join/<id>` an (ID Hex oder Base32, im Token immer Base32 klein). Der Verwaltungsdienst lässt so ein Token zusätzlich zur `oeffentliche_adresse` gelten. Das Spiel hat noch keinen eigenen Anmeldeweg beim Koordinator (Konten laufen über den Spielserver), das ist ein eigener Schritt (G1f).
- Gast-IP über den Fernzugang: Der Verwaltungsdienst verbindet sich je Gast selbst mit dem Spielserver und hängt `fern_ip`, `fern_zeit`, `fern_mac` an die WebSocket-Adresse. `fern_mac` ist HMAC-SHA256 mit dem Dienst-Geheimnis (`NPV_GEHEIMNIS` = `NPC_DIENST_GEHEIMNIS`) über `nivo-fern:<ip>:<zeit>`. Der Spielserver (`FernOrigin`, nur mit `--dienst`) übernimmt die Angabe nur mit gültiger Unterschrift und höchstens 120 s Zeitabstand, sonst zählt die TCP-Gegenstelle. Als IP gilt die des direkten Wegs. Läuft die Verbindung nach 1,5 s noch übers Relay, gilt `iroh:<Anfang der Knoten-ID>`. Am Listen-Server gilt `iroh:<Adresse>` wie bisher.
- Verwaltungsdienst mit mehreren Instanzen: den Fernzugang nur auf einer einschalten (`NPV_FERN=aus` bei den anderen).

**Lokaler Ende-zu-Ende-Lauf** (ohne Relay, alles auf einem Rechner):
1. Koordinator: `cd nivo-city-coordinator && NPL_PRIVAT_ERLAUBT=1 NPL_WEB=127.0.0.1:24572 cargo run -p npv-liste --bin npv-liste` (Port 24570). Web-Dashboard vorher einmal einrichten: `cargo run -p npv-liste --bin npv-liste -- betreiber`, dann http://localhost:24572.
2. Optional Relay: `cargo install iroh-relay@1.6.0 --features server` und dann `iroh-relay --dev` (http://127.0.0.1:3340). Sonst `NPV_RELAY_URL=aus`.
3. Spielserver (Godot, dediziert) auf 24560 wie in `SERVER.md`. Mit `--dienst` und `NPC_DIENST_GEHEIMNIS` gleich `NPV_GEHEIMNIS` sieht er die echten Gast-IPs.
4. Verwaltung: `cd nivo-city-server && NPV_GEHEIMNIS=$(printf 'g%.0s' {1..32}) NPV_SCHLUESSEL=$(printf 's%.0s' {1..32}) NPV_DB=speicher NPV_VERMITTLUNG=http://127.0.0.1:24570 NPV_RELAY_URL=aus NPV_FERN=0.0.0.0:24563 cargo run -p npv-verwaltung`. Im Log steht „Einladungscode: NIVO-…“.
5. Zwei Spielclients starten mit `NIVO_KOORDINATOR=http://127.0.0.1:24570 NIVO_RELAY=aus godot --path .`, dann unter „Mehrspieler → Adresse“ den Code eingeben. Danach steht der Server unter „Meine Server …“. Listen-Server: in einem Spiel hosten (Code oben rechts), im anderen den Code eingeben. Bei Serverpasswort erscheint der Zugangsdialog.
