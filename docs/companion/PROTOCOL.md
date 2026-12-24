# Companion protocol (NivOS)

How the phone app talks to a dedicated server or to a game on a computer. Machine-readable
message shapes: [messages.schema.json](messages.schema.json). Service side: `docs/COMPANION.md`
in nivo-city-server. Local games (single player and hosting): see "Local game" below.

## Connecting

1. Resolve the invite code at the coordinator: `GET /v1/aufloesen/<code|id>` → server `id`,
   addresses, relay.
2. Log in at the coordinator: `POST /konto/anmelden` `{name, passwort, server:
   "nivo://join/<id>"}` → `{token}`, valid for this server only.
3. Connect with iroh, ALPN `nivo-city/1`. Frames are 4 bytes length (big endian) plus UTF-8
   JSON.
4. First stream, access: `{"typ":"zugang","passwort","token"}` → `{"ok":true,…}`.
5. Second stream, header `{"typ":"companion","token":"<account token>"}` →
   `{"ok":true,"konto","nick"}` or `{"ok":false,"text"}`. Game messages follow on this stream.

Reconnect after the stream closes (token expired, ban, game server restarted).

## Pairing with the Nivo account (first choice)

A game where the player is logged in with the Nivo account (Settings → "Handy-App") asks the
coordinator for a pairing code (`POST /konto/kopplung/neu {geraet_token}`) and shows it as
QR code `nivo://konto/<code>` (5 minutes, once). Without a login the game shows no code.

1. The app redeems it: `POST /konto/kopplung/einloesen {code, geraet}` → `{geraet_token, konto,
   nick}`, a device login of the phone for the account (listed and revocable like any device).
2. The game reports where the account plays: `POST /konto/ort {geraet_token, ziel, adressen?,
   relay?, name?}` when joining a server (`ziel` = the server's `konten_ziel`) or while a local
   game runs (`ziel` = `nivo://handy/<id>` of its phone endpoint, with addresses and relay);
   `ziel: ""` on leaving. Renewed every minute, lapses after 150 s.
3. The app asks every few seconds: `POST /konto/ort/holen {geraet_token}`. On a change it gets
   a token for that target (`POST /konto/geraet/token {geraet_token, server: ziel}`) and connects:
   a server as under "Connecting", a local game as below with `{"typ":"handy","token"}`
   instead of the key. The local game accepts the token only for its own endpoint and only for
   the account logged in there. Targets the app cannot reach (`wss://…` without remote access)
   show a hint.

## Local game (pairing QR code)

Fallback for games without internet: the key pairing below. Settings shows it folded away
under "Ohne Internet koppeln".

A game with a local player (single player or hosting) opens a phone-only iroh endpoint
(`HandyHost`, Rust `fern/handy.rs`) with its own key `user://handy/iroh.key`, so the ID is the
same for every world. It is not announced via mDNS and not registered at the coordinator.
Settings → "Handy-App" shows two codes: the download page and the pairing link

`nivo://handy/<id>?k=<key>&r=<relay>&a=<ip:port>,…` (at most 3 addresses, only IPv4 if there is any)

The key (`user://handy/kopplung.txt`, 26 characters Base32) is the whole login: no account,
no coordinator. "Neuen Code erzeugen" rolls a new key and closes all paired phones.

1. Connect with iroh straight to the ID (relay and addresses from the link), ALPN as above.
2. One stream, header `{"typ":"handy","schluessel":"<key>"}` → `{"ok":true,"konto":"lokal",
   "nick","name"}` or `{"ok":false,"text":"Kopplung ungültig: …"}`. Messages follow on this
   stream exactly as on the companion stream; the phone acts as the local player.

The app keeps the link as its session and reconnects with it; a refused key sends it back to
the login. The phone's own camera opens the link in NivOS (`nivo` URL scheme). The endpoint
keeps working while the game is paused. No request limits apart from 4096 bytes per message.

## After connecting

The server sends `zustand` with `profil`, `geld`, `uhr`, `leben`, `handy`, `musik`. Later:

| `typ` | When |
|---|---|
| `leben_geaendert` | Shift, reputation, property or contacts changed; also when the own car is parked, driven or towed (`fahrzeuge` entry `eauto`: `x`, `z`, `yaw`, `abgestellt`, `modell`) |
| `geld_geaendert` | Money booked |
| `handy_geaendert` | Phone settings changed |
| `zustand` | Full snapshot again, e.g. when the player joins with the PC |
| `musik_stand` | The music player changed or the next track started (`musik`, see docs/concepts/MUSIK.md) |
| `kino_stand` | The cinema hall the character sits in changed (`kino`, `{}` outside, see docs/concepts/KINO.md) |
| `haustier_stand` | A pet was adopted, fed, renamed, taken along, left at home or given away (also in the game) |

Events reach all devices of the account. Replace the whole section you receive. `anfrage_id` in
an event may belong to another device; only treat it as yours in `fehler` and `pong`, which are
sent to the asking connection alone.

## Requests

All carry `anfrage_id` (integer). `spieler_id` is set by the server and may be omitted.

| `typ` | Fields |
|---|---|
| `schicht_starten` | `job` |
| `schicht_beenden` | – |
| `kontakt_aendern` | `kontakt`, `merken` (1 add, 0 remove) |
| `handy_aendern` | `aenderung`: object with the keys to set |
| `geraet_aendern` | `aktion` (`waehlen`, `huelle`), `geraet`, `huelle` (case id, `""` = none) |
| `handy_status` | `offen` (1 in the foreground, 0 not); no answer |
| `app_aendern` | `app`, `installieren` (1 install, 0 remove) |
| `nachricht_senden` | `an` (player id), `text` (at most 300 characters) |
| `post_gelesen` | `mit` |
| `spieler_liste` | – |
| `markt_holen` | – (answered with `markt_stand`) |
| `auftrag_einstellen` | `titel`, `text`, `art`, `lohn`, `tage` (docs/concepts/PHASE3_MARKT.md); costs `lohn` + 2 CR fee, the contractor gets `lohn` less 2 % |
| `auftrag_aendern` | `auftrag` (id), `aktion`; the second `ablehnen` splits the escrow (docs/concepts/PHASE3_MARKT.md) |
| `laden_starten` | `saeule` (station id); pays in advance (docs/concepts/PHASE4_MOBIL.md) |
| `laden_beenden` | – |
| `stadtplan_holen` | – (answered with `stadtplan` `{plan: {strassen, grenzen, saeulen, tarif}}`, only to this app) |
| `gebaeude_holen` | `teil` (answered with `gebaeude` `{teil: {teil, teile, gebaeude: [{h, p}]}}`, only to this app) |
| `ort_holen` | – (answered with `ort` `{ort: {x, z, yaw, modus}}`, `{}` if unknown) |
| `navi_ziel` | `x`, `z`, `name?`; or `loeschen: 1` (answered with `navi_route`, also sent to the game) |
| `taxi_angebot` | `x`, `z` (answered with `taxi_preis` `{angebot: {meter, preis, ziel}}`, only to this app) |
| `taxi_fahrt` | `x`, `z`, `name?`; books the fare from cash. `taxi_los` `{fahrt}` goes to this app and to the PC, where a taxi drives up and E gets in. Both only while the player is in the world, on foot at the kerb |
| `auto_orten` | – (answered with `auto_ort` `{ort: {x, z, yaw, geparkt, modell}}`, to this app and to the PC, where the own car blinks and honks if the player is near; `x`, `z` serve as a `navi_ziel`. While the player drives it, the driver's position) |
| `auto_holen` | – tow service: 25 CR from cash, brings the parked own car to the free kerb spot nearest home (else nearest the player), within 300 m; answered with `leben_geaendert` and `geld_geaendert`. Refused while it is driven, charging or already there (docs/concepts/PHASE4_MOBIL.md) |
| `gegenstand_aktion` | `aktion` (`verkaufen`, `wegwerfen`), `gegenstand`, `anzahl`; as the inventory in the game |
| `wohnung_holen` | `besitzer` (`""` = own), `adresse?` (a bought apartment the player uses or keeps empty; `""` = the home they live in) (answered with `wohnung_stand`, carrying `adresse` and `stand.wohnwert`). Another player's home only with the right to visit (see `besuch`) |
| `wohnung_aendern` | `adresse?` as for `wohnung_holen`; `aktion` as the furnishing editor: `setzen` `{teil, x, z, rot, farbe, wand?, y?}` (a stored piece is placed for free, else bought), `bewegen` `{uid, x, z, rot, farbe}`, `einlagern` `{uid}` back into the furniture storage, `entfernen` `{uid}` sells for 70 %, `oberflaeche` `{oberflaeche}`; storage only: `kaufen` `{teil, menge, farbe?}` (online, delivered into the storage), `lager_verkaufen` `{teil, farbe, menge}` (70 %) |
| `wohnung_pruefen` | `aktion`, `adresse?` as for `wohnung_aendern`; nothing changes (answered with `wohnung_pruefung` `{ergebnis: {fehler, kosten, erstattung}}`, `fehler` `""` = fine, only to this app) |
| `moebel_katalog_holen` | – (answered with `moebel_katalog` `{katalog: {angebote, max_menge, farben, lager}}`, only to this app; see below) |
| `wohnungen_holen` | – (answered with `wohnungen_liste` `{liste: [{adresse, name, typ, stand, einrichtbar}]}`, only to this app; bought apartments in state `selbst`/`leer` are `einrichtbar`) |
| `moebel_nutzen` | `besitzer` (`""` = own), `uid`, `adresse?`; `teil?` presses one control of the piece (door, tap, plate, light switch) and needs the player inside, `uid` `eingang` is the switch beside the entrance; or `sender` (station id of the home's radios, `uid` `""`). From the phone the owner only switches lamps, TVs and radios; sitting, sleeping and the fridge need the player inside. Answered with `moebel_genutzt` `{besitzer, uid, wirkung, text}` (`wirkung`: `sitzen`, `schlafen`, `aufstehen`, `an`, `aus`, `snack`, `spiegel`, `sender`, `duschen`, `baden`, `auf`, `zu`, `gedrueckt`, `licht_an`, `licht_aus`) and `wohnung_stand` |
| `besuch` | `aktion`: `klingeln` `{besitzer}`, `einlassen` `{besucher}` (door opener and invitation, 30 min), `recht` `{wert: nur_ich / kontakte / alle}`, `bewerten` `{besitzer, wert: "1"…"5"}` (after a visit). News `besuch_stand` `{besuch: {besitzer, besitzer_name, haus, ergebnis, besucher, besucher_name, recht}}` (`ergebnis`: `wartet`, `klingelt`, `herein`, `eingelassen`, `recht`, `bewertet`) goes to visitor and owner, also to the app |
| `musik_aendern` | `aenderung` `{aktion, …}` (docs/concepts/MUSIK.md); answered with `musik_stand`, also sent to the PC |
| `musik_katalog_holen` | – (answered with `musik_katalog` `{katalog: {basis_url, sender, titel}}`, only to this app) |
| `kino_holen` | – (answered with `kino_stand`) |
| `kino_aendern` | `aenderung` `{aktion, …}` (docs/concepts/KINO.md); answered with `kino_stand` to everybody in the hall. The phone cannot enter or leave: `betreten`, `verlassen`, `gemeldet` and `fehler` are refused |
| `haustier_holen` | – (answered with `haustier_stand`) |
| `haustier_aendern` | `tier` (id), `aktion` (`fuettern`, `umbenennen`, `aufenthalt`), `wert?`: the item for `fuettern` (`tierfutter` default, `leckerli`), the new name, or `daheim`/`dabei`; answered with `zustand` and `haustier_stand` |
| `laeden_holen` | – (answered with `laeden`, only to this app; see below) |
| `ping` | – (answered with `pong`; send one at least every 90 s) |

`wohnung_aendern` also carries the round-2 actions (no new request types; the game checks every one): `vorlage_speichern` `{name}`, `vorlage_anwenden` `{name | paket, kaufen?, probe?}` (takes from the storage, lists what is missing with its price, buys on `kaufen`), `vorlage_loeschen` `{name}`, `vorlage_teilen` `{name, an}` (contacts only), `paket_kaufen` `{paket}`; mood: `licht` `{uid, farbe, hell}` (colours `warm kalt pink cyan violett gruen gelb`, brightness 10–100), `schild` `{uid, text, farbe}` (1–16 characters, block list checked in the game), `szene` `{name}` (`abend`, `party`, `aus` or an own one), `szene_speichern` `{name}`; collecting: `tageskauf` `{teil}` (a piece of today's offer at 75 %, once per day; the game sets the day). `stand` then also holds `licht`, `schilder`, `szenen`, `szene`, `vorlagen`, `bericht`, `wohnwert` (with the part `haustier`) and `sammlung` `{tagesangebot, stile, besessen, gesamt, trophaeen}`. Reaching a furnishing goal may deliver a reward piece into the storage (`ziele[].stueck`).

Errors: `{"typ":"fehler","code","text","anfrage_id"?}` with codes `ungueltig`, `verboten`,
`zu_viele`, `leben`, `voll`, `markt`, `tier`, `laden`, `kino`.

Limits per connection: 5 requests/s (bursts of 15), 4096 bytes, 4 connections per account.

## The own apartment (`wohnung_stand`)

The apps get `{besitzer, stand}` of the own apartment after `wohnung_holen` and after every
change, also changes made on the PC. For the apps `stand` carries more than for the game:
`raum` `{breite, tiefe, hoehe, tuer_x, tuer_z}` (`hoehe` since the larger rooms; always take
the sizes from here), per piece in `moebel` `name`, `breite`, `tiefe`,
`montage` and `erloes` (sale value), `wand_name`, `boden_name` and the choosable
`oberflaechen` `[{id, name, art, preis}]` (Rust `leben/wohnung_handy.rs`). The PC sees a
change from the phone live while the player is inside the apartment. Answers to the own
requests also carry `lager` `[{teil, farbe, anzahl}]`, the furniture storage.

## Furniture trade (`moebel_katalog`)

Bought furniture belongs to the player and lies in the furniture storage until it stands in
the apartment (Rust `leben/moebel_lager.rs`, `moebel_angebot.rs`). The furniture store of the
city and the shop app sell from one catalog at the same prices; some pieces only in the
store (`weg` `geschaeft`) or only online (`online`). `angebote` lists the online way:
`{teil, name, kategorie, untergruppe, stil, montage, preis, erloes, breite, tiefe, hoehe,
weg, selten}`; `lager` the own storage with `name`, `kategorie`, `untergruppe`, `montage`,
`breite`, `tiefe` and `erloes` per entry. Pictures: `assets/textures/furniture_thumbs/<teil>.png`
of the game.

## Pets (`haustier_stand`)

App id `haustier` ("Haustiere", free). `haustier_stand` `{tiere, anfrage_id?}` comes after
`haustier_holen` and after every change of a pet, from the phone or in the game. `tiere` is
`{zeit, liste, max, vorrat: {tierfutter, leckerli}}`; per pet in `liste`: `id`, `art` (`hund`,
`katze`, `maus`, `esel`, `igel`), `art_name`, `name`, `fell` (fur name), `aufenthalt`
(`daheim`, `dabei`), `wohnt_in_wohnung` (false: the donkey lives in the yard), `mitnahme`
(`leine`, `frei`, `schulter`), `hunger` and `zuneigung` (0–100, settled at `zeit`, Unix
seconds), `laune` (`froh`, `zufrieden`, `hungrig`, `traurig`), `hunger_pro_stunde` and
`zuneigung_pro_stunde` (how the values move until the next update; affection only fades at
home), `seit`, `aktionen` (what `haustier_aendern` accepts now) and `futter` (items that would
be eaten now). Needs never tick on the server: the app may count on from `zeit` with the rates.
No pet dies or runs away; neglected ones are only hungry or sad. Petting, adopting and giving
away are only in the game. Feeding takes one piece from the inventory, as in the game; taking a
leash kind along (`hund`, `katze`, `esel`) needs a `leine`, and only one pet is along at a time.
The rules are in Rust (`native/rust/src/leben/haustier*.rs`); the stored section `tiere` is also
part of `zustand`.

## Phone settings (`handy`)

| Key | Values | Default |
|---|---|---|
| `hintergrund` | id | `standard` |
| `modus` | `hell`, `dunkel`, `system` | `dunkel` |
| `akzent` | `#rrggbb` | `#7b5cff` |
| `schrift` | `klein`, `normal`, `gross` | `normal` |
| `anordnung` | up to 64 ids, no duplicates (home screen layout, see below) | `[]` |
| `sprache` | `de`, `en` | `de` |
| `zeitformat` | `24h`, `12h` | `24h` |
| `einheiten` | `metrisch`, `imperial` | `metrisch` |
| `benachrichtigungen` | app id → bool (replaced as a whole) | `{}` |
| `ruhezeiten` | `{an, von, bis}`, minutes after midnight (partial) | off, 1320, 420 |
| `datenschutz` | `{online_sichtbar, ruf_sichtbar}` (partial) | true, false |
| `installiert` | read-only here; changed by `app_aendern` | system apps and jobs |
| `profilbild` | face expression id | `froh` |

`anordnung` is the app's home screen: grid entries, the marker `_dock`, then the dock apps;
`w.<kind>` entries are widgets. The server only checks the ids. An app id is 1–32 characters of
`a-z 0-9 _ . -`. One invalid value refuses the whole change.
The privacy options are stored only; nothing enforces them yet.

## The phone in the game (`handy_status`)

While in the foreground the app sends `handy_status` with `offen: 1` right away and then every
10 s; when it is hidden, locked or closed it sends `offen: 0`. The server counts it as closed
after 30 s of silence or when the connection ends. The state is never stored. The server tells
every connected game client (the own PC too) with `handy_zeigen` `{id, offen, handy: {modell,
farbe, huelle?: {farbe, muster}}}`; apps do not receive it. The character takes the phone out,
glances at it and holds it; in a car it sits in a holder at the windshield.

## Devices (looks only)

Part of `leben`: `handys` `[{id, modell, farbe, huelle}]`, loose cases `huellen`
`[{id, farbe, muster}]` and `aktives_handy`. Models `tasten`, `smartphone`, `falt`; patterns
`einfarbig`, `streifen`, `karo`, `punkte` (`native/rust/src/leben/handys.json`). Everyone
starts with a key phone. Model and case change nothing about what the app can do. Shops that
hand out devices and cases do not exist yet.

## Apps, messages and directory

After `zustand` the server sends `angebot` `{apps: [{id, name, preis, system, min_ansehen}],
jobs: [...]}` and `post_stand` `{post: {nachrichten: [{id, mit, von, text, zeit}], gelesen:
{mit: id}, namen}}`. A new message arrives as `nachricht_neu` `{nachricht}` (with `name`) at
both sides; `spieler` `{liste: [{id, name, online?, ansehen?}]}` answers `spieler_liste`.

- Prices are booked from cash; a bought app stays owned (`leben.apps_gekauft`).
- Each side keeps at most 100 messages; 10 messages per minute. A server mute or a switched-off
  chat also blocks private messages. They are not written to the admin chat log.
- `online` and `ansehen` of others (directory and `leben.kontakte`) follow their `datenschutz`.
- After a paid shift an NPC sends a note.

## Shops (`laeden`)

The phone finds the shops and vending machines of the city and navigates there (`navi_ziel`
with their `x`, `z`); it does not buy (buying happens in the game at the shop, see
[SHOPPING.md](../concepts/SHOPPING.md)).
`laeden_holen` is answered with

```json
{"typ": "laeden", "anfrage_id": 1, "laeden": {
  "an": true, "preis_prozent": 100,
  "orte": [{"id": "ramen@12_-40", "art": "ramen", "name": "Ramen-Bar", "x": 12.0, "z": -38.5,
            "offen": true, "oeffnet": 17, "schliesst": 6}],
  "arten": [{"id": "ramen", "name": "Ramen-Bar", "schild": "RAMEN", "oeffnet": 17,
             "schliesst": 6, "sortiment": [{"id": "ramen", "art": "gegenstand",
             "name": "Ramen-Schale", "preis": 9, "max": 5, "ansehen": 0}]}]}}
```

- `art`: the ids of `arten` (supermarket, discounter, organic, wine, cheese, pharmacy, four
  levels of clothes, electronics …); new ones may be added at any time. `offen` is computed from the game clock at the moment of
  the answer; `oeffnet` equal to `schliesst` means always open, hours may run past midnight.
- Goods with `art` `verzehr` (bars and clubs) are eaten or drunk at once and never appear in
  `inventar`.
- `preis` in `arten` is already the server's price (`preis_prozent` applied).
- `an: false`: the admin has closed the shops; the game refuses purchases.
- The owner's `leben` (in `zustand` and `leben_geaendert`) carries `laeden` `{an,
  preis_prozent}` and `sammlung` (ids of bought clothes and records); bought items appear in
  `inventar` with their names as before.

Admin world settings read by the game (`einstellungen.json`, live): `laeden` (bool, default
`true`) and `laeden_preis_prozent` (integer 10–1000, default 100).

## Home life (`wohnung_stand` additions)

The state of a home now also carries: `an` (uids of lamps, TVs and radios switched on),
`belegt` (seat or bed uid → player sitting or lying there), `sender` (station of the home's
radios), `besuch` (visit right), `bewertungen` (visitor → stars), and in answers `wohnwert`
`{gesamt, stufe, teile: [{id, name, punkte, max}], bereiche: [{id, name, da, gut}], tipps,
sterne, bewertungen, ziele: [{id, name, belohnung, erreicht}], wirkung: {erholung_prozent,
erholung_sekunden, aufschlag, besuch_ruf}}`. Pieces of the phone plan carry `nutzung` and
`ablage`. `wohnung_stand` after a change may carry `ziele` (goals reached now, paid with
`geld_geaendert`). Pieces placed from the phone may send `ort: "auto"`: wall pieces go to the
nearest wall, small pieces tapped onto a carrier stand on it.
