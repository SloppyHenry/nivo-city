//! Cinema: the picture and sound of a YouTube video, played by a browser in its own program
//! (`native/cinema_browser`) and kept at the position the server names.
//! The server side (who sits in which hall, what runs) is in `halls.rs`.
//! See `docs/tech/ADR_CINEMA_BROWSER.md`.

mod hall;
mod halls;
mod link;
mod screen;
mod sync;
mod video_id;
#[allow(dead_code)] // the browser program uses the other half
mod wire;
