//! Machinery of the works that is the same for every player: the hoist in the cooling tower and
//! the barriers of the gate. The server steps it, the clients compute the same picture from the
//! few numbers it sends.

mod lift;
mod node;
mod state;

#[cfg(test)]
mod tests;
