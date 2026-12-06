# Nivo City

**English** · [Deutsch](README.de.md)

![Boulevard at night](docs/screenshots/boulevard.png)

Nivo City is my game about a neon city where it's always night. You show up with almost nothing
and decide for yourself who you become: fries stand, street music, garbage runs, or shady stuff
down at the harbor. People talk, the police investigate, and at some point you buy land and put
your own tower on it.

It's early access and very much a work in progress. What already works: walking and driving
through the city, enterable buildings, a character editor, a full build mode to make your own
maps, and multiplayer with friends. Jobs, police, courts and all the life-sim parts are next. The
plan is in [docs/concepts/GAME_CONCEPT.md](docs/concepts/GAME_CONCEPT.md).

Downloads for Windows, macOS and Linux are on [nivo-game.de](https://nivo-game.de).

| | |
|---|---|
| ![Shop street](docs/screenshots/shops.png) | ![Build mode from above](docs/screenshots/build_mode.png) |
| Side streets full of neon | Build mode: streets, districts, houses, greenery, terrain |

<p align="center"><img src="docs/screenshots/characters.png" alt="Characters with monitor heads" width="420"></p>

## Playing together

Host a game and send your friends the invite code (`NIVO-XXXX-XXXX`). No port forwarding needed:
connections go directly where possible and through a relay otherwise. For a city that stays
online, there's a dedicated server with a web UI:
[nivo-city-server](https://github.com/SloppyHenry/nivo-city-server). The server list and central
accounts live in [nivo-city-coordinator](https://github.com/SloppyHenry/nivo-city-coordinator).

## Running it from source

You need [Godot 4.7](https://godotengine.org), Git LFS (for the models) and optionally Rust (for the
native parts; without it the game falls back to GDScript, but remote access won't work).

```bash
git lfs install && git clone https://github.com/SloppyHenry/nivo-city.git && cd nivo-city
tools/native_build.sh
godot --path .
```

Before committing, `./tools/check.sh` has to print `ALL GREEN`.

## Where things are

| Folder | What's in it |
|---|---|
| `src/` | Game code (GDScript, statically typed) |
| `native/` | Rust GDExtension: geometry kernels and the iroh network transport |
| `assets/` | Models, textures, audio, fonts, shaders |
| `resources/` | Game data: maps, cities, interiors, config |
| `tests/` | Unit tests |
| `tools/` | `check.sh`, build scripts, server export, release packaging, dev tools |
| `deploy/` | Docker image of the dedicated game server |
| `docs/` | [Architecture](docs/tech/ARCHITECTURE.md), [coding standards](docs/tech/CODING_STANDARDS.md), concepts, multiplayer |

## License

[MIT](LICENSE). The bundled fonts keep their own licenses (SIL OFL, see `assets/fonts/`).
