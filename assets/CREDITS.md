# Credits

The page "Mitwirkende & Lizenzen" of the game reads this table, `assets/audio/CREDITS.toml`
(sounds and menu music), `resources/musik/katalog.json` (radio) and
`resources/lizenzen/rust_pakete.json` (Rust packages, written by `tools/gen_rust_licenses.py`).
Keep one row per work: paths below `assets/` in backticks (`*` within a folder, `**` across
folders), author "this project" for our own work. Our own sounds, logos and icons are named one
by one, so that a new file without an entry is noticed (`tests/unit/test_licenses.gd`). The row of
`tools/release/linux_pakete.sh` is software that only the AppImage contains, the row of
`native/cinema_browser` is the browser program of the cinema.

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
| `models/**`, `models_fern/**` | All other 3D models, from the project's own Blender pipeline (`assets/models/manifest.json`) | this project | MIT (`LICENSE`) | `tools/dev/sync_assets.py` | |
| `textures/books/atlas.png` | Spines, covers and magazines of invented books (lettering in IBM Plex Sans, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | linked with `tools/dev/labels.py` |
| `textures/goods/atlas.png` | Packaging and signs of invented shop goods (lettering in Inter, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | linked with `tools/dev/labels.py` |
| `textures/labels/atlas.png` | Labels of invented drink and food brands (lettering in Inter, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | linked with `tools/dev/labels.py` |
| `textures/konzert/*.png` | Pictures of the invented bands for the LED walls of the concert arena | this project | MIT (`LICENSE`) | generated for this project | |
| `textures/led/*.png` | Moving pictures for LED walls | this project | MIT (`LICENSE`) | generated for this project | |
| `textures/led/film_*.webp` | Short loops for the LED walls of the clubs | this project | MIT (`LICENSE`) | generated for this project | |
| `models/bahnmoebel/*.glb` | Platform clock and departure board | this project | MIT (`LICENSE`) | made for this project | painted clock hands removed |
| `textures/bilder/*` | Paintings, film posters, cinema screens, posters, signs, carpets and boards for frames and rooms (lettering in Inter, IBM Plex, Silkscreen and Press Start 2P, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | |
| `textures/vinyls/atlas.png` | Vinyls, digits and lettering for tuned cars | this project | MIT (`LICENSE`) | drawn for this project | put together with `tools/tuning/vinyls.py` |
| `textures/surfaces/*` | Seamless walls, floors and ceilings with relief (stickers on some with lettering in IBM Plex, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | copied and linked with `tools/dev/labels.py` |
| `textures/street/posters.png`, `textures/street/signs.png` | Posters, timetable, maps, signs and stickers for street furniture, all bands, films and services invented (lettering in Inter, IBM Plex, Silkscreen and Press Start 2P, SIL Open Font License 1.1) | this project | MIT (`LICENSE`) | generated for this project | |
| `ui/radio/sender_blaue_stunde.png`, `ui/radio/sender_kino.png`, `ui/radio/sender_klavierbar.png`, `ui/radio/sender_nachtschicht.png`, `ui/radio/sender_neon84.png`, `ui/radio/sender_orbit.png`, `ui/radio/sender_pixelpark.png`, `ui/radio/sender_untergrund.png` | Logos of the eight radio stations | this project | MIT (`LICENSE`) | generated for this project | |
| `logo/nivo_logo.svg`, `logo/nivo_logo_660.png`, `logo/nivo_logo_1320.png` | Game logo | this project | MIT (`LICENSE`) | generated for this project | |
| `logo/nivo_icon.svg`, `logo/nivo_icon_256.png`, `logo/nivo_icon_1024.png`, `icons/icon_1024.png`, `icons/icon.ico`, `icons/icon.icns`, `icon.svg` | Game icons | this project | MIT (`LICENSE`) | generated for this project | |
| `ui/settings/*.webp` | Comparison pictures of the settings | this project | MIT (`LICENSE`) | screenshots of the game | |
| `tools/release/linux_pakete.sh` | AppImage runtime with libfuse, squashfuse, musl libc, mimalloc, zstd and zlib | AppImage project and the authors named in the license text | MIT, LGPL-2.1, BSD-2-Clause, BSD-3-Clause, Zlib (`licenses/AppImage-runtime.txt`) | https://github.com/AppImage/type2-runtime | |
| `native/cinema_browser` | Chromium Embedded Framework 156 with Chromium (browser program of the cinema, a package of its own) | The Chromium Embedded Framework Authors, The Chromium Authors | BSD-3-Clause (`licenses/CEF.txt`) | https://github.com/chromiumembedded/cef | |

## Radio music

The radio stations play free music that is not part of this repository: it is streamed from
the music pack (`basis_url` in `resources/musik/katalog.json`). Every track there is CC0 or
CC BY 4.0. Artists include HoliznaCC0, Komiku, Juhani Junkala (CC0), Kevin MacLeod
(incompetech.com) and Scott Buckley (scottbuckley.com.au) (CC BY 4.0). The full list with titles,
licences and sources is `CREDITS.md` of the pack and in the catalog itself; the game shows it
under "Mitwirkende & Lizenzen", the phone app shows artist and licence of the running track.
