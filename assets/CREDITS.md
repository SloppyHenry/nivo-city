# Credits

The page "Mitwirkende & Lizenzen" of the game reads this table, `assets/audio/CREDITS.toml`
(sounds and menu music), `resources/musik/katalog.json` (radio) and
`resources/lizenzen/rust_pakete.json` (Rust packages, written by `tools/gen_rust_licenses.py`).
Keep one row per work: paths below `assets/` in backticks (`*` within a folder, `**` across
folders), author "this project" for our own work. Our own sounds are named one by one, so that a
new file without an entry is noticed (`tests/unit/test_licenses.gd`).

| File | Work | Author | License | Source | Changes |
|---|---|---|---|---|---|
| `fonts/PressStart2P-Regular.ttf` | Press Start 2P | CodeMan38 | SIL Open Font License 1.1 (`fonts/PressStart2P-OFL.txt`) | https://github.com/google/fonts/tree/main/ofl/pressstart2p | |
| `fonts/Silkscreen-Regular.ttf`, `fonts/Silkscreen-Bold.ttf` | Silkscreen | Jason Kottke | SIL Open Font License 1.1 (`fonts/Silkscreen-OFL.txt`) | https://github.com/google/fonts/tree/main/ofl/silkscreen | |
| `fonts/IBMPlexSans-*.ttf`, `fonts/IBMPlexMono-*.ttf` | IBM Plex Sans, IBM Plex Mono | IBM Corp. | SIL Open Font License 1.1 (`fonts/IBMPlex-OFL.txt`) | https://github.com/IBM/plex | |
| `models/nivopixelv2/koerper/*.glb` | Ultimate Animated Character Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/ultimatedanimatedcharacter.html | bodies, outfits and animations of the 3D figures: heads removed, own shoes, materials and two own outfits added, scaled |
| `resources/musik/katalog.json` | Radio music | see the catalog | CC0 1.0, CC BY 4.0 | https://nivo-game.de/musik/v1/ | loudness normalized to -18 LUFS, re-encoded as MP3 |
| `audio/music/synthwave_loop.wav`, `audio/sfx/engine_loop.wav`, `audio/sfx/horn.wav` | Generated sounds: synthwave loop, engine, horn | this project | free (generated) | `tools/gen_audio.py` | |
| `audio/sfx/shop_bell.wav`, `audio/sfx/shop_till.wav`, `audio/sfx/vending_clunk.wav` | Generated sounds: shop bell, till, vending machine | this project | free (generated) | `tools/gen_shop_audio.py` | |
| `audio/sfx/siren_loop.wav` | Generated sound: siren | this project | free (generated) | `tools/gen_siren_audio.py` | |
| `models/**` | All other 3D models, from the project's own Blender pipeline (`assets/models/manifest.json`) | this project | own license | `tools/dev/sync_assets.py` | |
| `textures/labels/atlas.png` | Labels of invented drink and food brands (lettering in Inter, SIL Open Font License 1.1) | this project | own license | own Blender pipeline | linked with `tools/dev/labels.py` |

## Radio music

The radio stations play free music that is not part of this repository: it is streamed from
the music pack (`basis_url` in `resources/musik/katalog.json`). Every track there is CC0 or
CC BY 4.0. Artists include HoliznaCC0, Komiku, Juhani Junkala (CC0), Kevin MacLeod
(incompetech.com) and Scott Buckley (scottbuckley.com.au) (CC BY 4.0). The full list with titles,
licences and sources is `CREDITS.md` of the pack and in the catalog itself; the game shows it
under "Mitwirkende & Lizenzen", the phone app shows artist and licence of the running track.
