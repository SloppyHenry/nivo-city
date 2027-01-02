//! City simulation in Rust (lane network, routes, lights, cars and people).
//!
//! Pure Rust logic without Godot types, so it can be spread across several cores and
//! checked with `cargo test`. Numbers follow the GDScript version exactly:
//! stored values f32 (packed arrays, vectors), computed in f64 (GDScript float).
//! The Godot binding lives in `node.rs`.

// Driving logic uses `choose` and `random_lane`; before that only tests did.
#![allow(dead_code)]

pub mod bewohner;
pub mod car_damage;
pub mod crowd;
pub mod crowd_act;
pub mod crowd_advance;
pub mod crowd_budget;
pub mod crowd_cars;
pub mod crowd_chat;
pub mod crowd_classify;
pub mod crowd_crowding;
pub mod crowd_dodge;
pub mod crowd_dog_walk;
pub mod crowd_dogs;
pub mod crowd_doorstep;
pub mod crowd_fight;
pub mod crowd_graph;
pub mod crowd_groups;
pub mod crowd_guests;
pub mod crowd_hit;
pub mod crowd_hold;
pub mod crowd_kerb;
pub mod crowd_kinds;
pub mod crowd_math;
pub mod crowd_meet;
#[cfg(test)]
mod crowd_metrics;
#[cfg(test)]
mod crowd_metrics_why;
pub mod crowd_mood;
pub mod crowd_moves;
pub mod crowd_near;
pub mod crowd_night;
pub mod crowd_node;
pub mod crowd_node_bewohner;
pub mod crowd_node_places;
pub mod crowd_node_react;
pub mod crowd_node_state;
pub mod crowd_node_wishes;
pub mod crowd_person;
pub mod crowd_places;
pub mod crowd_posts;
pub mod crowd_react;
pub mod crowd_roads;
pub mod crowd_route;
pub mod crowd_routine;
pub mod crowd_senses;
pub mod crowd_social;
pub mod crowd_steer;
#[cfg(test)]
pub(crate) mod crowd_testcity;
pub mod crowd_traits;
pub mod crowd_trip;
pub mod crowd_venue;
pub mod crowd_visits;
pub mod crowd_walker;
pub mod crowd_water;
pub mod crowd_way;
pub mod crowd_weather;
pub mod driver;
pub mod driver_idm;
pub mod driver_lane;
pub mod driver_stop;
#[cfg(test)]
mod driver_tests;
pub mod follow;
pub mod gate;
pub mod heap;
pub mod house_seats;
pub mod jams;
pub mod knots;
pub mod lane_gaps;
pub mod lanes;
pub mod lights;
pub mod lost_dog;
pub mod night_guests;
pub mod night_stands;
pub mod nightlife;
pub mod nightlife_node;
pub mod node;
pub mod orca;
pub mod passengers;
pub mod patience;
pub mod pet_walk;
pub mod pet_walk_node;
pub mod rng;
pub mod road;
pub mod router;
pub mod services;
pub mod speeding;
pub mod station_runs;
pub mod stations;
pub mod steer;
pub mod stimulus;
pub mod street_cast;
pub mod street_events;
pub mod street_kind;
pub mod swerve;
pub mod traffic;
pub mod traffic_build;
pub mod traffic_cars;
pub mod traffic_events;
pub mod traffic_fires;
pub mod traffic_gaps;
mod traffic_light_rows;
pub mod traffic_node;
pub mod traffic_node_react;
pub mod traffic_node_show;
pub mod traffic_node_state;
pub mod traffic_node_stations;
pub mod traffic_node_taken;
pub mod traffic_on_foot;
pub mod traffic_people;
pub mod traffic_react;
pub mod traffic_services;
pub mod traffic_signals;
pub mod traffic_taken;
pub mod traffic_wreck;
pub mod turns;
pub mod walls;
pub mod way_out;
pub mod wish_texts;
pub mod wish_types;
pub mod wishes;
