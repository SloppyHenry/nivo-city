//! Vehicle dynamics for the game and the server: driving data per type ([`spec`]), the
//! player's car ([`body`], [`lift`]), body springs shared with the AI cars ([`chassis`])
//! and the engine sound ([`synth`]). Godot classes in [`node`] and [`synth_node`].

pub mod body;
pub mod chassis;
mod force;
pub mod lift;
mod node;
pub mod spec;
pub mod synth;
mod synth_node;
#[cfg(test)]
mod tests;
