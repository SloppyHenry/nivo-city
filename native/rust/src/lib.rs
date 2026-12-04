//! Native Rechenkerne für Nivo City (Godot-GDExtension).
//!
//! Hier liegt nur CPU-lastige Geometrie, die in GDScript zu langsam ist.
//! Jede Klasse hat ein GDScript-Gegenstück mit derselben Schnittstelle; fehlt
//! die Bibliothek, nutzt das Spiel automatisch die GDScript-Fassung.

use godot::prelude::*;

mod interior_slice;
mod junction_gate;
mod street_clip;
mod street_height;

/// Einstiegspunkt der Erweiterung (Symbol `gdext_rust_init`).
struct NivoCityNative;

#[gdextension]
unsafe impl ExtensionLibrary for NivoCityNative {}
