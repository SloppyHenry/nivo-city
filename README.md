# Nivo City

**English** · [Deutsch](README.de.md)

![Shop street at night](docs/screenshots/night_street.png)

A voxel neon city where it's always night. Arrive with nothing, pick your way up – fries stand,
taxi, harbor jobs or shady deals – and one day build your own tower. Early access, in active
development.

**Download:** Windows, macOS and Linux on [nivo-game.de](https://www.nivo-game.de).

| | |
|---|---|
| ![Skyline](docs/screenshots/skyline.png) | ![Rain at the harbor](docs/screenshots/rain.png) |
| ![Driving at night](docs/screenshots/driving.png) | ![Harbor from above](docs/screenshots/harbor.png) |

## What's in

- Walk and drive through a living city: crowds, traffic, taxis, weather and day/night
- Enterable shops and apartments, character editor
- Build mode for your own maps
- Multiplayer via invite code, no port forwarding –
  dedicated server: [nivo-city-server](https://github.com/SloppyHenry/nivo-city-server)
- Companion app NivOS on your phone

## From source

Needs [Godot 4.8](https://godotengine.org), Git LFS and Rust.

```bash
git lfs install && git clone https://github.com/SloppyHenry/nivo-city.git && cd nivo-city
tools/native_build.sh && godot --path .
```

Before committing: `./tools/check.sh` must print `ALL GREEN`. Architecture:
[docs/tech/ARCHITECTURE.md](docs/tech/ARCHITECTURE.md).

## License

[MIT](LICENSE). Bundled fonts keep their own licenses (SIL OFL, see `assets/fonts/`).
