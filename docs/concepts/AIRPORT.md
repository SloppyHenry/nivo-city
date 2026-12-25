# Airport

Terminal, pier, control tower, cargo hall, hangar, airfield fire station and car park, put together with
paving, an elevated road and fences. All parts are placed models of the map (`gebaeude.gesetzt`), so an
airport works on every map. `AirportModels` knows them.

- **Houses**: the footprint in the city is the hall alone (`WALLS`). What else stands at the ground (pillars
  of the pier, fence of the cargo yard, drive of the terminal) are walls of their own.
- **Floors and walls**: `native/rust/src/decks/parking_decks.json`, as for car parks ([PARKING.md](PARKING.md)).
  `tools/dev/airport_decks.py <collision folder>…` adds the airport from the collision meshes of the Blender
  side. Cars and people go up the ramp to the departures; the doors of both floors lead inside.
- **Paving** shows its near or its hand-built middle stage at any distance: a coarser one opens gaps between
  the squares. The halls stand 0.1 m higher, so that the paving never shows through their floors.
- **Parts that do not move yet**: gates, hangar doors, crane and boarding bridges. Inside a building they are
  hung by `InteriorStill` and block like walls. The car park has open lanes and is free of charge.
- **Lights**: `AirfieldView` draws the edge lights of runways and taxiways as dots that never get smaller than
  a few pixels, and gives masts and lanterns a real light near by.
- **Equipment**: vehicles, benches and lanterns are placed models too (`AirportModels.EQUIPMENT`,
  `tools/dev/karten/flughafen_dinge.gd`); only their outline is in the way.
- **Fire station**: its engines have bays (`station_bays.json`), but no way to a public street.
- **Neontal**: `tools/dev/karten/flughafen_bauen.gd` levels the ground (`flughafen_boden.gd`), places
  everything (`flughafen_plan.gd`, in a frame along the runway) and draws the street from the Schrotthof. It
  can be repeated on a changed map. The street closes a wide block; under a district name of its own it stays
  open country, so no house of the city moves.
