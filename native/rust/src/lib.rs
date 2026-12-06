//! Native Rechenkerne für Nivo City (Godot-GDExtension).
//!
//! Hier liegt CPU-lastige Geometrie, die in GDScript zu langsam ist. Jede dieser Klassen
//! hat ein GDScript-Gegenstück; fehlt die Bibliothek, nutzt das Spiel die GDScript-Fassung.
//!
//! Ausnahme zum ADR (docs/server/RELAY.md §2): die Leitung für Server ohne Portfreigabe
//! (`IrohLink`, `IrohServer`, iroh/QUIC). Die Protokolllogik bleibt in GDScript; ohne
//! Bibliothek gibt es nur Adresse und Port.

use godot::prelude::*;

mod car_gaps;
mod fern;
mod interior_slice;
mod iroh_lan;
mod iroh_link;
mod iroh_server;
mod json_check;
mod junction_gate;
mod sim;
mod street_clip;
mod street_height;

/// Einstiegspunkt der Erweiterung (Symbol `gdext_rust_init`).
struct NivoCityNative;

#[gdextension]
unsafe impl ExtensionLibrary for NivoCityNative {}
