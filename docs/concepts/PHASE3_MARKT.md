# Phase 3: timer jobs and the order market

All rules live in Rust (`native/rust/src/leben/jobs.rs`, `markt.rs`); GDScript stores, books and
transports (`MarketDesk`, `MarketRules`). The NivOS app only shows and asks.

## Timer jobs

`jobs.json` now has seven jobs from 6 minutes to 4 hours. Longer ones pay more per minute and some
need standing (`min_ansehen`). `kurierfahrt` costs a point of standing and gives street cred.
Shifts work as in phase 0: they run on the server whether game or app are open, ending early
pays pro rata without reputation. The character has no place in the world while working yet.

| Job | Duration | Pay | Standing | Street | Needs |
|---|---|---|---|---|---|
| Pommesbude | 8 min | 48 | +1 | | |
| Straße kehren | 6 min | 30 | +2 | | |
| Hunde ausführen | 20 min | 110 | +1 | | |
| Pakete ausfahren | 30 min | 180 | +1 | | 22 |
| Kurierfahrt ohne Fragen | 45 min | 320 | −1 | +3 | |
| Nachtschicht im Lager | 1 h | 400 | +2 | | 25 |
| Baustelle (Tagschicht) | 4 h | 1500 | +3 | | 30 |

## Order market

One market per world, saved as `markt` in `welt.sqlite` (dedicated servers; listen servers have no
companion and no market).

- **Posting** (`auftrag_einstellen` `{titel ≤ 60, text ≤ 300, art, lohn, tage}`): `art` is
  `bauen`, `besorgen`, `liefern` or `sonstiges`; pay 1–100 000 CR, run time 1–14 days. The pay
  leaves the cash at once into escrow (`treuhand:<id>`), plus a posting fee of 2 CR
  (`marktgebuehr:<id>`) that is never refunded. At most 5 own orders, 200 per world.
- **Taking** (`auftrag_aendern` `aktion: annehmen`): one contractor, never the client, at most 3
  taken orders per player.
- **Reporting** (`melden`, contractor): the client is asked to confirm. `zurueckgeben` reopens it.
- **Confirming** (`bestaetigen`, client): escrow goes to the contractor (`auftrag:<id>`) with
  +1 standing, less 2 % for the market (rounded down, so below 50 CR nothing). `ablehnen` sends it back to the contractor. The second rejection of the same
  contractor ends the order instead: the escrow is split, the contractor gets the larger half
  (`auftrag_geteilt:<id>`, no standing, less the same 2 %), the client the rest (`treuhand_teil:<id>`). The order
  carries `ablehnungen` (left out while 0); giving it back resets the count.
- **Withdrawing** (`zurueckziehen`, client): open orders any time, taken ones only after the
  deadline; the escrow comes back (`treuhand_zurueck:<id>`).
- **Deadlines** (settled every 30 s and before each market request): an open order past its
  deadline goes back to the client (the posting fee stays taken); a reported order not answered
  within 3 days is paid like a confirmed one.
- Everyone involved gets a note from „Auftragsmarkt“ in the messages and a fresh `markt_stand`
  `{auftraege: [...]}` (open orders plus the own ones, newest first, with `von_name` and
  `nehmer_name`). `markt_holen` asks for it.

The work itself is not checked: the client's confirmation decides. Deliveries of items wait for an
inventory (phase 6, online shop).

## Open questions

1. Rejecting is limited to one round (see above); an arbiter (admin) is still open.
2. Should the PC client show the market too (e.g. a board in the city)?
3. The fees (2 CR posting, 2 % payout) are a money sink; their size may need tuning.
