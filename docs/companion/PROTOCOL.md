# Companion protocol (NivOS)

How the phone app talks to a dedicated server. Machine-readable message shapes:
[messages.schema.json](messages.schema.json). Service side: `docs/COMPANION.md` in
nivo-city-server. Listen servers (hosting from the game) have no companion access.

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

## After connecting

The server sends `zustand` with `profil`, `geld`, `uhr`, `leben`, `handy`. Later:

| `typ` | When |
|---|---|
| `leben_geaendert` | Shift, reputation, property or contacts changed |
| `geld_geaendert` | Money booked |
| `handy_geaendert` | Phone settings changed |
| `zustand` | Full snapshot again, e.g. when the player joins with the PC |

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
| `ping` | – (answered with `pong`; send one at least every 90 s) |

Errors: `{"typ":"fehler","code","text","anfrage_id"?}` with codes `ungueltig`, `verboten`,
`zu_viele`, `leben`, `voll`.

Limits per connection: 5 requests/s (bursts of 15), 4096 bytes, 4 connections per account.

## Phone settings (`handy`)

| Key | Values | Default |
|---|---|---|
| `hintergrund` | id | `standard` |
| `modus` | `hell`, `dunkel`, `system` | `dunkel` |
| `akzent` | `#rrggbb` | `#7b5cff` |
| `schrift` | `klein`, `normal`, `gross` | `normal` |
| `anordnung` | up to 64 app ids, no duplicates | `[]` |
| `sprache` | `de`, `en` | `de` |
| `zeitformat` | `24h`, `12h` | `24h` |
| `einheiten` | `metrisch`, `imperial` | `metrisch` |
| `benachrichtigungen` | app id → bool (replaced as a whole) | `{}` |
| `ruhezeiten` | `{an, von, bis}`, minutes after midnight (partial) | off, 1320, 420 |
| `datenschutz` | `{online_sichtbar, ruf_sichtbar}` (partial) | true, false |
| `installiert` | up to 64 app ids | status, jobs, kontakte, einstellungen |

An app id is 1–32 characters of `a-z 0-9 _ . -`. One invalid value refuses the whole change.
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
