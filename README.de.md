# Nivo City

[English](README.md) · **Deutsch**

![Boulevard bei Nacht](docs/screenshots/boulevard.png)

Nivo City ist mein Spiel über eine Neon-Stadt, in der es immer Nacht ist. Du kommst mit fast
nichts an und entscheidest selbst, wer du wirst: Pommesbude, Straßenmusik, Müllrunde oder krumme
Dinger unten am Hafen. Die Leute reden, die Polizei ermittelt, und irgendwann kaufst du dir ein
Grundstück und stellst dein eigenes Hochhaus drauf.

Das Spiel ist im Early Access und noch mitten in der Entwicklung. Was schon geht: zu Fuß und mit
dem Auto durch die Stadt, Gebäude betreten, ein Charakter-Editor, ein kompletter Bau-Modus für
eigene Karten und Mehrspieler mit Freunden. Jobs, Polizei, Gericht und der ganze Lebenssim-Teil
kommen als Nächstes. Der Plan steht in [docs/concepts/GAME_CONCEPT.md](docs/concepts/GAME_CONCEPT.md)
(auf Englisch).

Downloads für Windows, macOS und Linux gibt es auf [nivo-game.de](https://nivo-game.de).

| | |
|---|---|
| ![Ladenstraße](docs/screenshots/shops.png) | ![Bau-Modus von oben](docs/screenshots/build_mode.png) |
| Seitenstraßen voller Neon | Bau-Modus: Straßen, Viertel, Häuser, Grün, Gelände |

<p align="center"><img src="docs/screenshots/characters.png" alt="Figuren mit Monitorköpfen" width="420"></p>

## Zusammen spielen

Spiel hosten und den Freunden den Einladungscode (`NIVO-XXXX-XXXX`) schicken. Portfreigabe
brauchst du nicht: Wenn es geht, verbinden sich alle direkt, sonst läuft es über ein Relay. Für
eine Stadt, die dauerhaft online bleibt, gibt es einen dedizierten Server mit Weboberfläche:
[nivo-city-server](https://github.com/SloppyHenry/nivo-city-server). Serverliste und zentrale Konten
liegen in [nivo-city-coordinator](https://github.com/SloppyHenry/nivo-city-coordinator).

## Aus dem Quellcode starten

Du brauchst [Godot 4.8](https://godotengine.org), Git LFS (für die Modelle) und optional Rust (für
die nativen Teile; ohne läuft das Spiel mit GDScript weiter, nur der Fernzugang geht dann nicht).

```bash
git lfs install && git clone https://github.com/SloppyHenry/nivo-city.git && cd nivo-city
tools/native_build.sh
godot --path .
```

Vor jedem Commit muss `./tools/check.sh` mit `ALL GREEN` durchlaufen.

## Was wo liegt

| Ordner | Inhalt |
|---|---|
| `src/` | Spielcode (GDScript, statisch typisiert) |
| `native/` | Rust-GDExtension: Geometrie-Kerne und der iroh-Netzwerktransport |
| `assets/` | Modelle, Texturen, Audio, Schriften, Shader |
| `resources/` | Spieldaten: Karten, Städte, Innenräume, Konfiguration |
| `tests/` | Unit-Tests |
| `tools/` | `check.sh`, Build-Skripte, Server-Export, Release-Pakete, Entwicklerwerkzeuge |
| `deploy/` | Docker-Image des dedizierten Spielservers |
| `docs/` | Doku auf Englisch: [Architektur](docs/tech/ARCHITECTURE.md), [Coding-Standards](docs/tech/CODING_STANDARDS.md), Konzepte, Mehrspieler |

## Lizenz

[MIT](LICENSE). Die mitgelieferten Schriften behalten ihre eigenen Lizenzen (SIL OFL, siehe `assets/fonts/`).
