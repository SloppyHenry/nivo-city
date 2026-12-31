//! Rides of the fair. The big wheel: its motion ([`wheel`]), who gets on and off and what the desk
//! of its operator does ([`site`]). The server decides, the clients let the same motion run on.

mod node;
mod plan;
mod site;
mod wheel;

#[cfg(test)]
mod tests;
