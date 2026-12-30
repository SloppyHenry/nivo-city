# Parking sites

Car parks, garages, truck yards, drive-ins: every placed model with bays. The rules are in Rust
(`native/rust/src/parking/`) and are the same for server and game; the server decides, the counter is
`ParkingDesk`. Nothing refers to a map: a site is a placed model, so it works wherever it is set.

## Sites and bays

- `parking_sites.json` holds bays (`felder`), barriers and lanes (`anlage`) of the known models. The
  models carry them as extras; `tools/dev/parking_sites.py` collects them.
- A site is named `<group/model>@<x>,<z>` (rounded to 0.1 m), a bay by its number in the model. A site
  moved by up to 30 m keeps its cars and tickets; a removed one lets everyone go free of charge.
- `tarif {frei_s, stunde, hoechstens, eintritt}` sets another price. Without it a site with barriers
  costs 1 CR per started game hour after two free ones, 20 CR at most; a site without is free.
- `fuer` on a bay keeps it for occupants whose id starts so (a station's own vehicle).

## Who stands where

There is one occupancy (`occupancy.rs`): `free_count`, `occupy`, `release`, `occupant`. Occupants are
`own:<player>`, `lent:<player>`, `city:<n>`, `unit:<vehicle>`; each has one bay at most. Decks lie above
each other, so a car reports its height (`hoehe` of `bewegung`); without it only sites with one level
are certain.

## Ticket and payment

- `parken_einfahrt` at the entrance: refused if every bay is taken or promised, if the vehicle is too
  tall, or if a rest from before cannot be paid. The time runs once the car is through.
- `parken_zahlen` inside, on foot or in the car: everything due or nothing. Then two game hours to
  leave; whoever stays longer pays only the difference.
- `parken_ausfahrt` always opens. Cash first, then the account; what is missing stays open and is due
  with the next parking. Without a ticket the way out is free.
- The ticket hangs on the car. Towing ends the stay and charges it; a borrowed car takes its ticket
  along when its driver leaves the game.

## Barriers

Opened for one car, closed once that car is through or after 30 s without it. Never closes on a car or a
person. A game that gets no answer for 10 s opens the way out by itself (`help_seconds`). A car without a
driver in a lane goes to the next free bay after two minutes, free of charge (`parken_umgesetzt`).

`parken_stand` tells everyone the free bays per site and level and which barriers are up, whenever that
changes; each player also gets the own ticket. Tickets, open rests and bays of own cars are saved
(`parkanlagen`).

## The models in the city

Seven models in `assets/models/parken`, offered in the map editor in the tab and category "Parken"
(`ParkingModels`). `park_underground_interior` is part of the underground car park: it comes along with
the entry and is not offered. A car park set by hand makes overlapping planned houses give way.

- **Levels and walls**: `native/rust/src/decks/` holds floors, walls and outdoor things of every model
  (`parking_decks.json`, written by `tools/dev/parking_decks.py` from the collision meshes of the Blender
  side). `ParkingDecks` places them on server and game alike. The footprint of a car park is no
  obstacle like that of a house; only its walls, hedges, lamps and machines are.
- **Heights**: somebody stands on the highest floor that can be stepped onto from where they are, never
  on the one above. Feet ask through `WalkDecks`.
- **Camera**: walls and ceilings shorten its distance (`ParkingDecks.free_share`).
- **Ground**: `ParkingModels.HOLES` opens the ground over ramp and stairs (`GroundOpenings`).
- **What can be seen**: `ParkingWorld` has one `ParkingSiteView` per site. Within 150 m it adds rooms,
  furniture list, lights, barriers, lane signals and the number of free bays, all after `parken_stand`.
- **Use key**: `ParkingUse` offers the ticket at the entrance, paying at a machine on foot, and the way
  out. A lowered boom stops cars only, people walk past it.

After a change of the models: `tools/dev/parking_sites.py`, then `tools/dev/parking_decks.py <collision
folder>`. The tests in `decks/tests.rs` check that a car fits into every bay and that every bay is
reached on foot. `tools/dev/karten/parkanlagen_plaetze.gd` measures a lot on the default map.
