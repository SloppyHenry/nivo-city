# Inventory, NPC orders and mini-games

Builds on [PHASE0_SYSTEMS.md](PHASE0_SYSTEMS.md) (section `leben`) and section 4 of
[GAME_CONCEPT.md](GAME_CONCEPT.md) (jobs with a mini-game). All rules live in Rust
(`native/rust/src/leben/`); GDScript stores, transports and shows. Everything below is part of the
player section `leben`, so it is saved in `welt.sqlite`, in single player saves and sent with
`willkommen` and `leben_geaendert`.

## 1. Inventory (`inventar`)

```json
"inventar": [{"id": "pommes", "anzahl": 2, "name": "Pommes-Tüte"}]
```

- Items are data (`gegenstaende.json`: `id`, `name`, `stapel` = most pieces per stack).
- At most 12 stacks. Adding and removing is all or nothing.
- No client message adds or removes items; orders and mini-games do.
- Loading drops unknown items and clamps counts to the stack size. `name` is added for the client
  only.
- Client: **I** shows the inventory card in the top left. **Tab** switches its tabs: items,
  real estate (count, type, place), vehicles (type, model, battery), money and reputation. All
  of it comes from the server's snapshot; the card only shows it.

## 2. NPC orders (`npc_auftrag`)

- Orders are data (`npc_auftraege.json`): `npc`, `titel`, `text`, `mitgeben` (items handed over
  when taken), `braucht` (items handed in), `lohn`, `ruf_ansehen`, `ruf_strasse`, `belohnung`
  (extra items).
- Only NPCs in the contact list offer orders. The section sent to the client carries the offer as
  `npc_angebot`.
- One order at a time: `{"id", "titel", "seit"}`.
- **Take:** the handed-over items must fit. **Hand in:** the needed items must be there; pay goes
  to the wallet like a wage (`lohn:<order>`). **Give up:** handed-over items go back as far as they
  are still there; no pay.
- Places are not checked yet: an order is handed in from anywhere.

## 3. Mini-games (`minispiel`)

A job may name a mini-game (`jobs.json`, field `minispiel`). The first one is **`theke`** at the
fries stand:

- Only during a shift of a job with that game; at most 5 rounds per shift (`schicht.runden`).
- Start: the server draws 4 orders of 1–3 items (pommes, currywurst, cola, mayo) from a seed.
- End: the client sends what it served. Order within one order does not matter. Answers later than
  60 s after the start count as no hit.
- Pay: 4 CR tip per correct order. From 3 hits a bag of fries, with 4 hits a currywurst too, into
  the inventory (left out if it does not fit). The last result stays in `minispiel.ergebnis`.
- Client: **J** opens the orders card, **K** a counter round; keys **1–4** add an item, **Enter**
  serves the order, **Backspace** starts it over.

## 4. Messages

Client → server (rejected with `fehler`, code `leben`):

| `typ` | Fields |
|---|---|
| `npc_auftrag` | `aktion`: `annehmen` / `abgeben` / `abbrechen`, `auftrag`: text |
| `minispiel` | `aktion`: `starten` / `beenden`, `spiel`: text, `antworten`: list of lists of 0–3 |

Answers are `leben_geaendert` and, with pay, `geld_geaendert`.

## Open questions

1. Orders have no place: they are taken and handed in anywhere.
2. Items cannot be thrown away, sold or given to other players yet.
3. Only one mini-game (`theke`); street sweeping or the lock game come later with the same field.
4. Tips also send the wage note to the phone.
