# Credits

| File | Work | Author | License | Source |
|---|---|---|---|---|
| `fonts/PressStart2P-Regular.ttf` | Press Start 2P | CodeMan38 | SIL Open Font License 1.1 (`fonts/PressStart2P-OFL.txt`) | https://github.com/google/fonts/tree/main/ofl/pressstart2p |
| `fonts/Silkscreen-Regular.ttf`, `fonts/Silkscreen-Bold.ttf` | Silkscreen | Jason Kottke | SIL Open Font License 1.1 (`fonts/Silkscreen-OFL.txt`) | https://github.com/google/fonts/tree/main/ofl/silkscreen |
| `audio/music/*.wav`, `audio/sfx/*.wav` | Generated sounds (synthwave loop, engine, city ambience, horn, UI) | this project (`tools/gen_audio.py`) | free (generated) | `tools/gen_audio.py` |
| `assets/models/**/*.glb` | Original 3D models from the project's own Blender pipeline | this project (synced with `tools/dev/sync_assets.py`) | own license | `assets/models/manifest.json` |
| `textures/labels/atlas.png` | Labels of invented drink and food brands (lettering in Inter, SIL Open Font License 1.1) | this project | own license | own Blender pipeline, linked with `tools/dev/labels.py` |

## Radio music

The radio stations play free music that is not part of this repository: it is streamed from
the music pack (`basis_url` in `resources/musik/katalog.json`). Every track there is CC0 or
CC BY 4.0. Artists include HoliznaCC0, Komiku, Juhani Junkala (CC0), Kevin MacLeod
(incompetech.com) and Scott Buckley (scottbuckley.com.au) (CC BY 4.0). The full list with titles,
licences and sources is `CREDITS.md` of the pack and in the catalog itself; the phone app shows
artist and licence of the running track.
