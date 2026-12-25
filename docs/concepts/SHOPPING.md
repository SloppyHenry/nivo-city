# Shopping by hand

There is no buying menu in shops with a sales room. One walks in, takes goods from the shelf,
carries them to the till and pays. Catalogue: `native/rust/src/leben/geschaefte.json` (kinds of
shops) and `gegenstaende.json` (goods with `gruppe` and shop price `laden`).

## 1. In the shop

| Step | What happens | Keyboard / mouse | Pad |
|---|---|---|---|
| Basket or cart | taken at the stack beside the door, if the kind has one (`koerbe`) | F / left | X |
| Look at goods | name, price and stock hang at the compartment in the middle of the view | mouse, Tab: next one | right stick, D-pad |
| Take | one piece leaves the shelf and lies in the basket or the hands; at a counter the staff hands it over | F / left | X |
| Put back | the piece looked at, else the last one | R / right | B |
| Fitting room | the own figure wears what is carried, A/D or D-pad for the next piece; own clothes can be put on at their rail | F | X |
| Demonstration | devices of the electronics shop light up and say what they do | E | Y |
| Till | goods on the belt or counter; at the self-service till every piece is scanned; the display shows the sum | F / left | X |
| Pay | money, inventory and bag change in one step | F / left | X |

- Clothes go straight into the own collection, big pieces (`schau`: furniture, televisions) are
  delivered into the furniture storage.
- Bought things are of use: eat, drink, read, care (Enter / A in the inventory, others see it),
  put on, furnish, or give to a resident close by (G / D-pad left; they like the player more).
- In a shop the camera looks past the right shoulder from close by, so the figure does not cover
  the goods (`OrbitCamera.shoulder`); corner marks show which compartment is meant. With goods in
  hand the till wins over a counter right behind it.
- In the fitting room the figure turns to the open curtain; the mirror shows its back.
- All signs are text; colour never says anything alone.
- An order card with number keys is left where nobody walks through: pubs, clubs, noodle bars,
  vending machines, the hairdresser and shops in houses without a sales room
  (`ShopRules.COUNTER_KINDS`, `ShopOrder`).

## 2. Rules (server)

The server decides everything (`native/rust/src/einkauf/`, desk `StoreDesk`); clients only ask.

- **A piece belongs to one customer** from the moment it is taken. The second one gets a refusal.
- **Price, money, room in the inventory, standing and opening hours** are checked by the server.
  Paying is still possible after closing time, taking is not.
- **Stock:** each compartment holds what fits into it. A sold piece is back after 40 s.
- **Leaving without paying:** whoever is more than 0.7 m outside the sales area with unpaid
  goods sets off the alarm. Everything goes back on the shelf, the basket too. No fine, no
  crime. Pieces on the delivery list are no theft: the list is simply dropped.
- Goods left lying (15 min without any action) and those of a player who disconnects go back.
- Nothing of a basket is saved; after a restart all shelves are full.

Messages: `laden_aktion` {laden, aktion, ziel, ware}, answered with `laden_stand` {laden, stand:
{fehlt, kunden}} to everybody within 60 m, and `laden_ereignis` {laden, wer, was, summe} for
`bezahlt` and `alarm` (`StoreMessage`).

## 3. Floor plan and goods

Server and clients compute the same plan from the house and the kind of shop (`plan.rs`), so only
changes travel over the network.

- Houses with a sales room are in `raeume.json`, sizes of goods in `waren.json`. Both are written
  by `python3 -B tools/dev/shop_rooms.py`; run it after every import of houses, shop furniture or
  goods.
- A house model with `laden_json` brings its own furniture and places for goods
  (`warenplaetze_json`). All others get simple shelves, fridges, counters, rails and tills; a
  test walks to every compartment of every kind of shop.
- A house with its own shop furniture takes no other kind of shop; goods its list does not name
  get a compartment of a ware that has several. A house whose own furniture is no shop
  (`einrichtung_json` without `laden_json`) has no sales room. More houses are furnished as a
  shop than the city has shops of that kind: the others show full shelves, but nothing is sold.
- A good without a model gets a simple shape in its size.
- Goods are drawn as one `MultiMesh` per ware (`StoreGoods`), furniture as one mesh.
- Shelves baked into an older house model are cut out when its ground floor is loaded
  (`InteriorModel`, `StoreRooms.cleared`).
- Warm lamps hang over the sales area; the house's own coloured lights are toned down there
  (`StoreLight`).
- Pictures for inventory and hotbar are rendered from what stands on the shelf:
  `tools/dev/bilder/item_thumbs.gd`. After new models of goods delete the old pictures of these
  goods first, existing ones stay.

## 4. Checks

- Rules: `cargo test einkauf`, desk and view: `tests/unit/test_store_desk.gd`.
- One player, four kinds of shop, keyboard and pad, with frame times: `tools/dev/laden/einkauf.gd`.
- Two games on a dedicated server: `tools/dev/laden/laden_zwei.sh`.
