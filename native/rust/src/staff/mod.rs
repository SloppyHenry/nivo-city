//! Who works in a building, where and at what: people with a job who do their rounds between the
//! places of their work ([`rounds`]) and answer when they are spoken to ([`words`]). Everything
//! is a pure function of the building and the clock, so the server and every player see the same
//! people without a word on the wire.
//!
//! A building gets its staff by an entry in `staff.json` (model, people, places); the ways between
//! the places are worked out by `tools/dev/innenraum/staff_ways.gd` and stand in `staff_ways.json`.

mod node;
mod plan;
mod rounds;
mod words;

#[cfg(test)]
mod tests;
