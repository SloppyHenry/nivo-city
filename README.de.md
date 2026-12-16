# Nivo City

[English](README.md) · **Deutsch**

![Ladenstraße bei Nacht](docs/screenshots/night_street.png)

Eine Voxel-Neonstadt, in der es immer Nacht ist. Du kommst mit nichts an, arbeitest dich hoch –
Pommesbude, Taxi, Hafenjobs oder krumme Dinger – und baust irgendwann dein eigenes Hochhaus.
Early Access, mitten in der Entwicklung.

**Download:** Windows, macOS und Linux auf [nivo-game.de](https://www.nivo-game.de).

| | |
|---|---|
| ![Skyline](docs/screenshots/skyline.png) | ![Regen am Hafen](docs/screenshots/rain.png) |
| ![Nachtfahrt](docs/screenshots/driving.png) | ![Hafen von oben](docs/screenshots/harbor.png) |

## Was drin ist

- Zu Fuß und mit dem Auto durch eine lebendige Stadt: Passanten, Verkehr, Taxis, Wetter, Tag und Nacht
- Läden und Wohnungen zum Betreten, Charakter-Editor
- Bau-Modus für eigene Karten
- Mehrspieler per Einladungscode, ohne Portfreigabe –
  eigener Server: [nivo-city-server](https://github.com/SloppyHenry/nivo-city-server)
- Begleit-App NivOS fürs Handy

## Aus dem Quellcode

Braucht [Godot 4.8](https://godotengine.org), Git LFS und Rust.

```bash
git lfs install && git clone https://github.com/SloppyHenry/nivo-city.git && cd nivo-city
tools/native_build.sh && godot --path .
```

Vor jedem Commit muss `./tools/check.sh` `ALL GREEN` melden. Architektur:
[docs/tech/ARCHITECTURE.md](docs/tech/ARCHITECTURE.md).

## Lizenz

[MIT](LICENSE). Die mitgelieferten Schriften behalten ihre eigenen Lizenzen (SIL OFL, siehe `assets/fonts/`).
