# Music and radio

The city has radio stations, and every player has a music player of their own. The PC plays
it, the phone app (NivOS, "Musik") controls it and can take it over: then the music streams to
the phone and the PC goes quiet.

## Stations

Stations, tracks and their licences are listed in `resources/musik/katalog.json`. Every track
is free music (CC0 or CC BY 4.0, no NC, no SA). The audio files are not part of the
repository: they are served as MP3 from `basis_url` of the catalog (the music pack) and fetched
on demand. The game keeps up to 400 MB of them in `user://musik/`. Credits of the pack:
`CREDITS.md` next to the catalog on the music server, and per track in the app.

| Station | Genre |
|---|---|
| Night Shift FM | Lo-fi & chillhop |
| Neon 84 | Synthwave & retrowave |
| Blue Hour | Jazz & lounge |
| Piano Bar | Piano |
| Orbit | Ambient & space |
| Midnight Cinema | Cinematic & neoclassical |
| Pixel Park | Chiptune & game beats |
| Underground | Downtempo, dub & electronic |

All of them follow the shared mood of the game: a dark city at night, warm and calm.

## Modes

- **Radio** (`modus: "radio"`): the station plays "live". Order and position follow from the
  wall clock alone (each round over all tracks is a new shuffle, seeded by station and round),
  so everyone tuned in hears the same. No skipping or seeking; pause and resume rejoins live.
- **Library** (`modus: "liste"`): the tracks of a station or the favourites in order, or
  shuffled. Pick a track, skip, go back, seek.
- **Favourites**: up to 300 tracks, the pseudo station `favoriten` (library only).

## Where it plays

`ausgabe` is `pc` or `handy`. With `handy` the PC is silent and the phone that took over
streams the track from the music server at the reported position. Only that phone plays; the
others show "other phone".

## Car stereos

A tuned car can carry a stereo in the boot (part `nc_koffer_anlage_1` to `_3`; the older
`nc_koffer_sound` counts as the smallest). The driver turns it up with B (`musik_aendern`
`{aktion: "laut", an}`), then everyone near hears what plays in the car, up to 15, 30 or 50 m.

- The server decides and sends no sound: others get `auto_musik` `{titel, beginn_ms, stufe, laut}`
  with the `profil` while the driver sits in the own car, the stereo is up and the music runs
  (`auto_musik.rs`, `MusicDesk`). Players inside a building get the places of the loud cars
  nearby with `auto_musik_nah` (`StereoBroadcast`), as they don't see the drivers.
- `CarStereo` plays at most the three nearest ones, each on its own bus: more bass for a bigger
  stereo, quieter and dull behind houses, more so indoors. "Musik aus fremden Autos" in the audio
  settings sets the volume, down to off; then nothing is fetched either.
- Cones and light strips move on the beat (`takt.json`), calmly with "Blitzlicht reduzieren".

## Rules and flow

All rules are in Rust (`native/rust/src/leben/musik.rs`, Godot class `MusikNative`):
the stored section, changes, settling elapsed time, the live radio programme. Times are Unix
milliseconds; nothing ticks.

- The server keeps the section `musik` per player (saved with the world and save games).
- `musik_aendern {aenderung: {aktion, …}}` comes from PC or phone, `MusicDesk` applies it and
  sends `musik_stand` to the PC and every phone of the account.
- `MusicClock` starts the next track when the running one ends and sends `musik_stand` again.
- `musik_stand.musik` carries the section plus `laeuft` (the track), `url`, `position_ms`,
  `rest_ms`, `jetzt_ms` and `sender_name`. Clients count the position on from the moment it
  arrived. Elapsed time is settled before every state, also after a move: while nothing is
  heard the clock rests, and a stale track would never be followed by a next one.
- `traegt_kopfhoerer`: the figure wears headphones, i.e. music runs for it on the PC or the
  phone and no loudspeaker (vehicle, own apartment, room radio) plays it. Others get it with
  the `profil`.
- The PC tries a failed or stuck download three times, then skips the track (own list) or tries
  again later (live radio) and says so. If nothing sounds although something should, it asks
  for the state again.
- `,` / `.` (pad: LB) tune what is heard: the own radio in a vehicle and at home, or the radio
  standing in the room (`moebel_nutzen` with `sender`).
- Without the Rust library there is no radio; the game keeps its built-in music.

### Actions (`aenderung.aktion`)

| aktion | fields | |
|---|---|---|
| `sender` | `sender`, `modus?` | tune into a station (radio) or play it as a list |
| `titel` | `titel`, `sender?` | play a track of a station or of the favourites (library) |
| `spielen`, `pause` | – | |
| `weiter`, `zurueck` | – | library only; back within 3 s goes to the previous track |
| `springen` | `pos_ms` | library only |
| `ausgabe` | `ausgabe` (`pc`, `handy`) | |
| `lautstaerke` | `wert` (0–100) | |
| `zufall` | `an` (bool) | new shuffle each time |
| `favorit` | `titel`, `an` (bool) | |

## The music pack

Built outside the repository from the downloaded originals: loudness normalized to -18 LUFS,
MP3 (VBR, ~115 kbit/s, 44.1 kHz stereo), one folder per station, plus `katalog.json` and
`CREDITS.md`. A new pack version gets a new path (`/musik/v2/`) and a new `basis_url`.

## Car radio

In a vehicle the mouse wheel steps through the stations (order of the catalog, from Rust
`nachbar_sender`); the station is tuned in once the wheel rests for a moment. The radio dial
(`RadioDial`) shows the station big in its colour between its neighbours, with genre and
running track, on every change and when getting in. Station logos are picked up from
`assets/ui/radio/sender_<id>.png` (square, transparent background); without one the dial
shows the initials.

## Light show

Clubs with stage lamps run a light show to their programme (`native/rust/src/show`, shown by
`LightShow` and `LightRig`). It follows from track, position and place alone, so all players see
the same scenes.

- `resources/musik/takt.json` holds the bars and the strength of every track. After adding tracks
  to the catalog run `tools/musik_takt.py` with the folder of the music pack; a test fails for
  tracks that are not measured.
- Scenes change with phrases of eight bars: calm, washes of color, build-up, one dark beat, a
  short strobe, drop.
- Lamps are a list, not part of the house: `technik_json` at the root of the house model, or
  `resources/lichtshow/<house>.json`, which also names the LED walls. Mirror balls in the list
  turn slowly (`DiscoBall`). The models are in `assets/models/innen/technik`.
- Never more than three flashes a second, whatever runs; "Blitzlicht reduzieren" turns them into
  a slow swell. Rust tests check both for every track of the clubs.
- A lighting desk can override scene, color, speed, width and brightness (`desk.rs`,
  `LightRig.set_desk`); all values are limited there. See below.
- LED walls (`flaechen` next to the lamps: place, `rot`, `breite`, `hoehe`) show pictures from
  `assets/textures/led` in three layers. `screen.rs` moves them: they glide, turn and grow a
  little on the beat, but brightness changes by at most a tenth and never quickly.

## Desks for light and sound

Stands of the kinds `dj` (both), `lichtpult` (light) and `tonpult` (sound) in `nachtleben_json`
are desks. Whoever takes the stand gets the controls (`StagePlay`, `StageCard`) and looks into
the hall; without anybody there the show runs by itself.

- The server decides (`StageDesk`, rules in `native/rust/src/show/console.rs`): only the player
  at the stand may change it, the house must be open, every value is limited, at most 16 changes
  a second. Leaving the place, the game or the house resets the desk.
- Light: scene, color, brightness, movement, speed, haze, trusses (only with `hub_m` at the
  lamps), strobe, blackout. Strobe lasts four seconds and needs a pause of four. The limits of
  the light show for flashes stay in force, also with "Blitzlicht reduzieren".
- Sound: loudness, bass, mids, highs, reverb, echo, filter. `HallSound` puts the music of the
  house on the bus `Saal`; a limiter keeps it from getting louder than the music setting.
  Players hear it only while they hear the music of the house.
- Keys: 1-5 scene, space strobe, B blackout, R automatic, Esc or F leave. Pad: LB/RB scene,
  X strobe, Y blackout, View automatic, B leave.
- For games at a desk the server keeps the last 32 presses with their distance to the beat and
  a rating (`StageDesk.presses`).
- Checks: `tests/unit/test_stage_desk.gd`, `tools/dev/npc/pult.gd` (window) and
  `tools/dev/npc/pult_zwei.sh` (two players).
