//! Stadtsimulation in Rust (Spurnetz, Routen, später Ampeln, Autos und Leute).
//!
//! Reine Rust-Logik ohne Godot-Typen, damit sie auf mehrere Kerne verteilt und mit
//! `cargo test` geprüft werden kann. Zahlen folgen der GDScript-Fassung genau:
//! gespeicherte Werte f32 (Packed-Arrays, Vektoren), gerechnet wird in f64 (GDScript-float).
//! Die Godot-Anbindung liegt in `node.rs`.

// Fahrlogik (Etappe 3) nutzt `choose` und `random_lane`; bis dahin nur von Tests.
#![allow(dead_code)]

pub mod crowd;
pub mod driver;
pub mod gate;
pub mod heap;
pub mod lanes;
pub mod lights;
pub mod node;
pub mod rng;
pub mod road;
pub mod router;
pub mod traffic;
