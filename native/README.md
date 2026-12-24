# native: Rust GDExtension

GDExtension based on [godot-rust/gdext](https://github.com/godot-rust/gdext). Only CPU-heavy work
that is measurably too slow in GDScript goes here, plus the network transport for remote access.
Reasoning and selection rules: `docs/tech/ADR_RUST_GDEXTENSION.md`.

## Layout

| Path | Content |
|---|---|
| `nivo_city_native.gdextension` | Godot entry with the libraries per platform |
| `rust/src/lib.rs` | Entry point of the extension |
| `rust/src/street_clip/` | Clipping of street surfaces (counterpart: `src/world/streets/street_clip.gd`) |
| `rust/src/street_height.rs` | Heights on junction surfaces (counterpart: `StreetCluster.height_at`) |
| `rust/src/junction_gate.rs` | Crossing turn paths in the lane network (counterpart: `JunctionGate.build`) |
| `rust/src/interior_slice.rs` | Floor slicing of interiors (counterpart: `InteriorMesh.slice_surfaces`) |
| `rust/src/iroh_link.rs`, `iroh_server.rs`, `fern/` | Remote access via iroh (`docs/multiplayer/REMOTE_ACCESS.md`) |
| `rust/src/leben/` | Game rules: reputation, property, jobs, contacts (`docs/concepts/PHASE0_SYSTEMS.md`); Rust only, no GDScript version |
| `rust/src/cinema/` | Cinema: halls, playlist, playing in step, link to the browser program (`docs/concepts/KINO.md`) |
| `cinema_browser/` | The browser program of the cinema, built on its own (`tools/cinema_browser/`) |
| `bin/` | Built libraries (not in the repository) |

## Rules

- Every geometry class has a GDScript version with the same interface. A bridge (e.g.
  `StreetClipRust`) picks the Rust version when the library is loaded.
- Results are bit-identical to the GDScript version; unit tests compare both
  (e.g. `tests/unit/test_street_rust.gd`).
- Functions that run on Godot threads (floor building, streets in the background) need the gdext
  feature `experimental-threads`; it is enabled.
- At most 300 lines per file; `cargo fmt` and `cargo clippy -D warnings` are clean.

## Building

```bash
tools/native_build.sh
```

`tools/check.sh` runs it by itself. Without `cargo` the game falls back to the GDScript versions
(remote access is then unavailable).
