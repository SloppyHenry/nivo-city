# Phase 0: reputation, property, jobs, contacts

Base systems from [GAME_CONCEPT.md](GAME_CONCEPT.md) that the game and, later, the NivOS companion
app need. All rules live in Rust (`native/rust/src/leben/`, testable with `cargo test`); GDScript
only stores, transports and shows the data. The server decides everything.

## 1. The player section `leben`

One JSON object per player, next to `profil` and `geld`. It is part of `welt.sqlite`, of single
player saves and of the snapshot in `willkommen`.

```json
{
  "ruf": {"ansehen": 20, "strassenruf": 0},
  "immobilien": [{"id": "wg-3", "typ": "wg_zimmer", "x": 12.0, "z": -4.0, "seit": 1800000000}],
  "fahrzeuge": [{"id": "rad-1", "typ": "fahrrad", "modell": "platzhalter", "x": 0.0, "z": 0.0,
                 "seit": 1800000000, "akku": 100, "akku_max": 0}],
  "schicht": {"job": "pommesbude", "name": "Pommesbude", "start": 1800000000, "ende": 1800000480},
  "kontakte": [{"id": "npc:imbiss_chefin", "art": "npc", "seit": 1800000000}]
}
```

`schicht` is missing while the player is not working. All times are **Unix seconds of the server**
(wall clock), not game seconds: the game clock stops with the server, an app needs real times.

A world or save without `leben` loads with the defaults. Broken entries are dropped one by one,
the rest is kept. Without the native library the server keeps the section untouched and refuses
life requests.

## 2. Reputation

| Value | Range | Start |
|---|---|---|
| `ansehen` (standing) | 0–100 | 20 |
| `strassenruf` (street cred) | 0–100 | 0 |

Every change is clamped to the range. Heat, record, credit rating and skills are not part of
phase 0.

## 3. Property

- **Property (`immobilien`):** `id`, `typ`, position `x`/`z`, `seit`.
- **Vehicle (`fahrzeuge`):** additionally `modell` (placeholder `platzhalter`) and `akku` (0–100 %)
  and `akku_max` (Wh, 0 = no battery). The battery fields are stored only; nothing drains or
  charges them yet.
- At most 32 of each. An id is unique per player.
- Rust offers `erhalten` (receive), `abgeben` (remove) and `uebertragen` (move between two
  players, all or nothing). No client message creates or moves property: buying and trading come
  with shops.

## 4. Jobs

Definitions are data (`native/rust/src/leben/jobs.json`, compiled into the library):

| `id` | Name | Duration | Pay | Standing | Contact |
|---|---|---|---|---|---|
| `pommesbude` | Pommesbude | 480 s (8 game hours) | 48 CR | +1 | `npc:imbiss_chefin` |
| `strasse_kehren` | Straße kehren | 360 s (6 game hours) | 30 CR | +2 | `npc:bauhof_leiter` |

A job may also name `ruf_strasse` (street cred gain) and `min_ansehen` (requirement).

- **Start:** only without an active shift. Stores `start` and `ende`.
- **Settlement:** no ticking progress. A shift whose `ende` has passed is paid when the server next
  looks at the player: at login, before any life request, and once per game minute while
  connected. Offline time therefore counts. A shift is paid exactly once.
- **Ending early:** pays `lohn × worked / duration`, rounded down, without reputation or contact.
- **Full shift:** full pay, reputation, and the employer becomes a contact.
- Pay goes to the cash with the reason `lohn:<job>`, or to the account if the cash is full. If
  neither has room, the shift is kept and paid later.
- A clock that jumps backwards counts as zero time worked.

## 5. Contacts

- NPC contacts are data (`kontakte.json`): `id`, `name`, `rolle` (`haendler`, `tierarzt`,
  `auftraggeber`).
- Players are contacts with `art: "spieler"`.
- New players know the vet and the dealer. Employers are added by a full shift.
- A player may remember any player the server knows (online or not), without consent, and forget
  any contact. NPC contacts
  cannot be added by request.
- At most 100. In outgoing messages every entry also carries `name` and, for NPCs, `rolle`.

## 6. Messages

Client → server (all with `anfrage_id`, `spieler_id`; rejected with `fehler`, code `leben`):

| `typ` | Fields |
|---|---|
| `schicht_starten` | `job`: text |
| `schicht_beenden` | – |
| `kontakt_aendern` | `kontakt`: text (contact or player id), `merken`: 1 add, 0 remove |

Server → client:

| `typ` | Fields |
|---|---|
| `leben_geaendert` | `leben`: object; `anfrage_id` if it answers a request |

`willkommen` and the save snapshot carry `zustand.leben`. The periodic `zustand` (once per game
minute) does **not**, to keep traffic small. Money from a shift arrives as `geld_geaendert`. Guest
requests pass the existing `RateGuard` of the connection.

## 7. Client

The HUD line in the top right shows standing, street cred and the active job with the remaining
time (computed with the client's clock, display only). Debug builds: **F10** starts a shift at the
fries stand or ends the running one.

## Open questions

Assumptions made for phase 0, to be confirmed:

1. Starting standing 20, street cred 0.
2. Shift lengths follow "1 game day ≈ 24 min" (1 game hour = 1 real minute). Longer app-friendly
   shifts (hours) only need other numbers in `jobs.json`.
3. Shifts have no place yet: they can be started anywhere, and the player need not stay online.
   Job locations, mini-games and job levels come later.
4. Ending early pays pro rata but gives no reputation.
5. No limit on shifts per day.
6. Should `ruf` of other players ever be visible? Currently only your own.
7. Decided: player contacts need no consent.
8. Property of an offline player can be transferred by the server only; trade rules are open.
