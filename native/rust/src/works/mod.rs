//! Machinery of the works that is the same for every player: the hoist in the cooling tower, the
//! barriers of the gate, and the machines worked at a desk. The server steps it, the clients compute the same picture from the
//! few numbers it sends.

mod device;
mod lift;
mod node;
mod state;
mod wind;

pub use state::Place;

#[cfg(test)]
mod tests;
