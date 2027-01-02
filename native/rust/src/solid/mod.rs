//! Everything that stands in the street and does not give way: lamps, traffic lights, trunks,
//! benches, stops, stalls, fences, railings and tunnel walls. One grid ([`grid::Solids`])
//! answers for the figure on foot, the player's car and the people on the sidewalk; the
//! outlines come from the models ([`shapes`]), those of large buildings from [`ground_plan`].

pub mod escape;
pub mod grid;
pub mod ground_plan;
#[cfg(test)]
mod ground_plan_tests;
mod ground_ring;
pub(crate) mod node;
pub mod shapes;
#[cfg(test)]
mod tests;
