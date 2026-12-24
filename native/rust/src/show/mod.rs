//! Light show of clubs and stages: what every lamp does follows from the track that plays, the
//! position in it and the place alone, so all players see the same. Bars and strength of the
//! tracks are measured beforehand (`resources/musik/takt.json`, `tools/musik_takt.py`).
//! A lighting desk may override the automatic show ([`desk::Desk`]).
//!
//! track + position -> [`beat::Moment`] -> [`scene::Cue`] -> [`lamp::State`] per lamp ->
//! [`frame::Frame`], the finished instance buffers.

pub mod beat;
pub mod console;
pub mod console_node;
#[cfg(test)]
mod console_tests;
pub mod desk;
pub mod frame;
pub mod lamp;
pub mod node;
pub mod rig;
pub mod scene;
pub mod screen;
pub mod slew;
pub mod sound;
pub mod space;
#[cfg(test)]
mod tests;

/// FNV-1a with a number, stable everywhere.
pub fn hash(text: &str, number: u64) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for b in text.bytes().chain(number.to_le_bytes()) {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0100_0000_01b3);
    }
    h ^ (h >> 29)
}
