# native: Rechenkerne in Rust

GDExtension auf Basis von [godot-rust/gdext](https://github.com/godot-rust/gdext).
Hierher kommt nur CPU-lastige Geometrie, die in GDScript messbar zu langsam ist.
Begründung und Auswahlregeln stehen in `docs/technik/ADR_RUST_GDEXTENSION.md`.

## Aufbau

| Pfad | Inhalt |
|---|---|
| `nivo_city_native.gdextension` | Godot-Eintrag mit den Bibliotheken je Plattform |
| `rust/src/lib.rs` | Einstiegspunkt der Erweiterung |
| `rust/src/street_clip/` | Zuschnitt der Straßenflächen (Gegenstück: `src/world/streets/street_clip.gd`) |
| `rust/src/street_height.rs` | Höhen auf Kreuzungsflächen (Gegenstück: `StreetCluster.height_at`) |
| `rust/src/junction_gate.rs` | Kreuzende Abbiegewege im Spurnetz (Gegenstück: `JunctionGate.build`) |
| `rust/src/interior_slice.rs` | Etagenschnitt der Innenräume (Gegenstück: `InteriorMesh.slice_surfaces`) |
| `bin/` | gebaute Bibliotheken (nicht im Repo) |

## Regeln

- Jede Rust-Klasse hat eine GDScript-Fassung mit derselben Schnittstelle. Eine Brücke (z. B. `StreetClipRust`) wählt die Rust-Fassung, wenn die Bibliothek geladen ist.
- Ergebnisse sind bitgleich zur GDScript-Fassung; ein Unit-Test vergleicht beide (`tests/unit/test_street_rust.gd`).
- Funktionen, die von Godot-Threads aus laufen (Etagenbau, Straßen im Hintergrund), brauchen das gdext-Feature `experimental-threads`; es ist eingeschaltet.
- Höchstens 300 Zeilen pro Datei; `cargo fmt` und `cargo clippy -D warnings` sind sauber.

## Bauen

```bash
tools/native_build.sh
```

`tools/check.sh` ruft das Skript selbst auf. Ohne `cargo` läuft das Spiel mit den GDScript-Fassungen weiter.
