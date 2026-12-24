//! Concert arena: which band plays when, what the LED walls show, and who is in the audience.
//! Everything follows from the clock and the place alone, so all players see the same without
//! a word on the wire.
//!
//! hours -> [`programme::Moment`] -> [`audience::Audience`] -> figures near the camera and the
//! instance buffer of all others ([`node::ArenaNative`]).

pub mod audience;
pub mod node;
pub mod programme;
#[cfg(test)]
mod tests;
