# Nivo City

Lebenssimulation in einer Neon-Stadt, in der es immer Nacht ist: ehrlich arbeiten oder gaunern, mit Ruf, Akte, Polizei und Justiz, Besitz und Bauen. Einzelspieler und Mehrspieler mit dediziertem Server.

- Engine: Godot 4.7, GDScript (statisch typisiert)
- Prüfen: `./tools/check.sh`
- Architektur: `docs/technik/ARCHITEKTUR.md`, Spielidee: `docs/konzepte/SPIELKONZEPT.md`, Server: `docs/server/SERVER.md`

Zugehörige Repos: `nivo-city-server` (Verwaltungsdienst mit Weboberfläche), `nivo-city-coordinator` (Serverliste und zentrale Anmeldung). Für Docker und die Ende-zu-Ende-Läufe liegen alle drei nebeneinander im selben Ordner.

## Ordner

| Ordner | Inhalt |
|---|---|
| `src/` | Spielcode (Autoloads, Kern, Welt, Figuren, Bau-Modus, UI) |
| `assets/` | Modelle, Texturen, Audio, Schriften, Shader |
| `resources/` | Spieldaten: Stadtplan, Karten (`karten/`), Städte (`staedte/`), Innenräume, Konfiguration |
| `tests/` | `unit/` (Unit-Tests), `helpers/` (gemeinsame Test-Hilfen), Testlauf `test_runner.gd` |
| `tools/` | `check.sh` (Qualitäts-Gate), `server/`, `fern/`; `dev/` mit `abnahme/`, `messung/`, `bilder/`, `ui/`, `karten/`, `innenraum/` |
| `docs/` | `technik/`, `konzepte/`, `server/`, `referenz/` |
| `deploy/` | Docker-Dateien für den dedizierten Server |
| `mockup/` | Browser-Mockups als Vorlage für Look und Verhalten |
| `archiv/` | ältere Editor-Versionen, nicht mehr aktiv |
