//! Native compute kernels for Nivo City (Godot GDExtension).
//!
//! CPU-heavy geometry that is too slow in GDScript lives here. Each of these classes
//! has a GDScript counterpart; if the library is missing, the game uses the GDScript version.
//!
//! Exception to the ADR (docs/multiplayer/REMOTE_ACCESS.md): the line for servers without port
//! forwarding (`IrohLink`, `IrohServer`, iroh/QUIC). The protocol logic stays in GDScript;
//! without the library there is only address and port.

use godot::prelude::*;

mod alignment;
mod ambience;
mod arena;
mod boats;
mod car_gaps;
mod car_light;
mod cinema;
mod city_ground;
mod city_map;
mod decks;
mod door_steps;
mod editor_fast;
mod einkauf;
mod fern;
mod free_memory;
mod greenery;
mod ground_mix;
mod hausart;
mod house_core;
mod house_snap;
pub(crate) mod interior;
mod interior_shaft;
mod interior_slice;
mod iroh_lan;
mod iroh_link;
mod iroh_server;
mod json_check;
mod junction_gate;
mod klang;
mod landscape;
mod leben;
mod lizenzen;
mod map_check;
mod map_edge;
mod mesh_cut;
mod mesh_stages;
mod metro;
mod mobil;
mod namen;
mod near_field;
mod nearest_street;
mod neon;
mod no_go;
mod parking;
mod paving;
#[allow(dead_code)] // the map server uses the rest
mod plan_geo;
mod qr_code;
mod rides;
mod show;
mod sim;
mod solid;
mod staff;
mod street_bed;
mod street_clip;
mod street_cover;
#[allow(dead_code)] // the map server uses the rest
mod street_cut;
mod street_height;
mod street_kind;
mod street_light;
mod street_profile;
mod street_seams;
mod street_sweep;
pub(crate) mod terrain_tools;
mod terrain_views;
mod underground;
pub(crate) mod vehicle_dynamics;
pub(crate) mod water;
#[cfg(target_os = "linux")]
mod wayland_end;
mod wetter;
mod works;
mod world_fast;

/// Entry point of the extension (symbol `gdext_rust_init`).
struct NivoCityNative;

#[gdextension]
unsafe impl ExtensionLibrary for NivoCityNative {
    #[cfg(target_os = "linux")]
    fn on_stage_deinit(stage: InitStage) {
        if stage == InitStage::Scene {
            wayland_end::keep_awake(); // the window goes next
        }
    }
}
