//! City simulation in Rust (lane network, routes, lights, cars and people).
//!
//! Pure Rust logic without Godot types, so it can be spread across several cores and
//! checked with `cargo test`. Numbers follow the GDScript version exactly:
//! stored values f32 (packed arrays, vectors), computed in f64 (GDScript float).
//! The Godot binding lives in `node.rs`.

// Driving logic uses `choose` and `random_lane`; before that only tests did.
#![allow(dead_code)]

pub mod car_damage;
pub mod crowd;
pub mod crowd_budget;
pub mod crowd_cars;
pub mod crowd_chat;
pub mod crowd_classify;
pub mod crowd_crowding;
pub mod crowd_dog_walk;
pub mod crowd_dogs;
pub mod crowd_doorstep;
pub mod crowd_graph;
pub mod crowd_groups;
pub mod crowd_hit;
pub mod crowd_kerb;
pub mod crowd_meet;
#[cfg(test)]
mod crowd_metrics;
pub mod crowd_moves;
pub mod crowd_node;
pub mod crowd_places;
pub mod crowd_route;
pub mod crowd_routine;
pub mod crowd_social;
pub mod crowd_steer;
#[cfg(test)]
pub(crate) mod crowd_testcity;
pub mod crowd_traits;
pub mod crowd_trip;
pub mod crowd_visits;
pub mod crowd_walker;
pub mod driver;
pub mod driver_idm;
pub mod follow;
pub mod gate;
pub mod heap;
pub mod lane_gaps;
pub mod lanes;
pub mod lights;
pub mod node;
pub mod orca;
pub mod pet_walk;
pub mod pet_walk_node;
pub mod rng;
pub mod road;
pub mod router;
pub mod steer;
pub mod swerve;
pub mod traffic;
pub mod traffic_node;
pub mod traffic_wreck;
pub mod walls;
