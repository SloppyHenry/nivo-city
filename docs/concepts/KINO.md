# Cinema

Several halls and a drive-in where players watch a YouTube video together, in step. One player
shares a video from the phone (NivOS, app "Kino") while the character is in a hall; everybody in
the hall sees and hears it from where they sit. People, seats and heads in front of the screen
belong to it.

The server only knows video id, position and list. It never carries picture or sound: every PC
plays the video with the official YouTube player in a browser program of its own
(`native/cinema_browser`, see `docs/tech/ADR_CINEMA_BROWSER.md`).

## Halls

`resources/kino/saele.json` lists the halls of the building models `xxl_kino` and `autokino` with
area and screen, in model space. A cinema works as soon as one of these models stands in the city.
On the server a hall is `<group/model@x,z>` (`gebaeude`) and the hall id (`saal`). It comes to life
with the first viewer and ends with the last one; nothing is saved.

- The game reports entering and leaving (`betreten`, `verlassen`). The server drops viewers who
  are more than 90 m from the building or offline.
- The first viewer is the host. If the host leaves, the next one takes over.
- Only the host controls the film until `rechte` allows everyone.
- A private hall lets in only those whom the host invited (`einlassen`).

## Buildings

- `freizeit/xxl_kino` is a house one walks into (`resources/interiors/innenraeume.json`), all
  floors in one piece. Furniture and seats come from the lists of the model, never baked in.
- House light: the model's `saallicht_json` says which lamps and lights belong to a hall
  (`HallLights`). It goes down while the film runs, to a third in a pause (`CinemaLight`). The
  lights cast no shadows, so only those of the hall the player is in shine.
- `freizeit/autokino` is a yard (`YardModels`): only what stands there is solid, lanes and
  terrace have floors of their own, the bays are in `parking_sites.json`. Admission is free, so
  the barriers of the model are left out.
- `tools/dev/kino/kino_probe.gd` puts both on a copy of the map, takes pictures, walks into the
  halls, shares films and drives a car into a bay.

## Changes (`kino_aendern`)

`aenderung` is `{aktion, …}`; refused changes are answered with `fehler` (code `kino`).

| `aktion` | Fields | Who |
|---|---|---|
| `teilen` | `link` (YouTube address), `titel?`, `jetzt?` (true: at once, else to the end of the list) | control |
| `spielen`, `pause`, `weiter` | – | control |
| `springen` | `position_ms` | control |
| `liste_entfernen` | `nummer` | control |
| `liste_verschieben` | `nummer`, `nach` (new place from 0) | control |
| `liste_leeren` | – | control |
| `rechte` | `alle` (bool) | host |
| `privat` | `an` (bool) | host |
| `einlassen`, `gastgeber` | `spieler` (id) | host |
| `betreten` | `gebaeude`, `saal` | game only |
| `verlassen` | – | game only |
| `gemeldet` | `video`, `titel`, `dauer_ms`: what the player learned | game only |
| `fehler` | `video`, `code`: the video cannot be played; from the host it starts the next one | game only |

Links are read in Rust (`video_id.rs`): only YouTube hosts, only an 11-character video id and a
start time are kept. No address ever reaches another player or the browser program. The list holds
50 films.

## State (`kino_stand`)

Goes to every device of everybody in the hall after each change; `{}` outside.

`gebaeude`, `saal`, `film` `{nummer, video, titel, dauer_ms, von}` (`{}` = none), `position_ms` when
the message was sent, `laeuft`, `liste` (films), `leute` `[{id, name}]`, `gastgeber` (id),
`alle_steuern`, `privat`, `darf_steuern` (this player).

## In step

Each game follows the position of the server (`sync.rs`): gaps of more than 1 s by a jump, smaller
ones by a slightly different speed. During advertising jumps have no effect, so they get rarer;
afterwards the film catches up.

## Without the browser program

The program is about 330 MB and not part of the game. It is looked for in `user://kino/`. If it is
missing, hangs or fails three times, the screen shows the still picture of the model and the game
goes on. It runs only while a film is on in the hall the player is in.

## Admin

The server setting `kino` (true/false) switches all cinemas off. Single player and hosted games use
the same code as a dedicated server.

## Facade and forecourt

`FacadeLook` holds the glow of the large cinema's panes and sign board: the common window light
blows out areas this large. `Forecourts` paves the lot from the entrance facade to the sidewalk
and keeps plants and furniture out of the view of the entrance. Both are tables by model key.
