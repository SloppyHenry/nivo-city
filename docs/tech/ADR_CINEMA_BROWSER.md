# ADR: Browser for the cinema screen

Status: proposed. macOS (Apple M1) measured, Linux, Windows and Steam Deck not yet run.

## Decision so far

Use [Godot CEF](https://github.com/dsh0416/godot-cef) 2.2.1 (MIT, Rust, Chromium 156) with the official YouTube IFrame player. The game serves the player page on `127.0.0.1`, which gives the player a normal web origin. The server only ever sends video id, position and state.

## Measured on macOS, Godot 4.8

| Question | Result |
|---|---|
| Picture and sound | Work at 1280x720 (`hd720`). Sound is captured and played by an `AudioStreamPlayer3D` at the screen. |
| GPU path | Broken. Default settings fail with "Metal snapshot requires a tracked texture"; with `GODOT_MTL_SYNC_MODE=none` the picture freezes after the start. |
| CPU path | Works. Use `enable_accelerated_osr = false` on macOS. |
| Load of the game process | About 9 % CPU without and 37 to 49 % with the browser in the test room, plus helper processes. |
| Memory | Helper processes about 0.7 GB resident in sum (shared pages counted more than once). |
| Frame time | Not measured: the machine was too busy for valid numbers. |
| Sync of two games | Within about 0.1 s once settled, measured on the audible sound; a few seconds off while joining, up to about 0.5 s in the window around a seek. |
| Crash of GPU or page process | The game keeps running. After a page crash it gets `render_process_terminated`. |
| Crash inside the game process | Not covered. Chromium's main part runs in the game process. |

## Compressed size per platform

Linux x86_64 190 MB, Windows x86_64 186 MB, macOS universal 309 MB (two architectures).

## Constraints

- The prebuilt Chromium has VP9, AV1 and Opus but no H.264 or AAC.
- The extension always passes `no-sandbox`.
- The request filter, used as an allow list, blocks foreign web pages (tested), but not `file://` addresses set by the game itself (tested). The game must never pass on an address, only a checked video id.
- The extension must be loaded at game start. Chromium itself starts with the first screen and stays until the game ends.
- The macOS bundle is signed ad hoc; signing and export with the game are untested.
