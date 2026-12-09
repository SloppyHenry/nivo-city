//! A player's life: reputation, property, jobs, contacts and inventory (docs/concepts/PHASE0_SYSTEMS.md).
//!
//! Pure logic without Godot types, checked with `cargo test`. Times are Unix seconds handed in
//! by the caller, so nothing ticks: progress is settled when someone looks. The Godot binding
//! lives in `node.rs`.

// Removing and transferring property is only used by tests until shops exist.
#[allow(dead_code)]
pub mod besitz;
// Handing out devices and cases is only used by tests until shops exist.
#[allow(dead_code)]
pub mod geraet;
pub mod handy;
// Removing items is only used by tests until NPC orders exist.
#[allow(dead_code)]
pub mod inventar;
pub mod jobs;
pub mod kontakte;
pub mod laden;
mod lesen;
pub mod markt;
mod markt_node;
mod node;
pub mod post;
mod post_node;
mod praesenz;
pub mod ruf;
pub mod weltspeicher;

use serde::Serialize;

use besitz::{Fahrzeug, Immobilie};
use geraet::{Geraet, Huelle};
use inventar::Posten;
use jobs::Schicht;
use kontakte::Kontakt;
use ruf::Ruf;

/// The player section `leben`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Leben {
    pub ruf: Ruf,
    pub immobilien: Vec<Immobilie>,
    pub fahrzeuge: Vec<Fahrzeug>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub schicht: Option<Schicht>,
    pub kontakte: Vec<Kontakt>,
    /// Owned phones; never empty.
    pub handys: Vec<Geraet>,
    /// Owned cases that are on no phone.
    pub huellen: Vec<Huelle>,
    pub aktives_handy: String,
    /// Paid apps; they can be installed again for free.
    pub apps_gekauft: Vec<String>,
    /// Carried items (`inventar.rs`).
    pub inventar: Vec<Posten>,
}

impl Leben {
    /// The life of a new player at time `jetzt`.
    pub fn neu(jetzt: i64) -> Leben {
        Leben {
            ruf: Ruf::default(),
            immobilien: Vec::new(),
            fahrzeuge: Vec::new(),
            schicht: None,
            kontakte: kontakte::start_kontakte(jetzt),
            handys: vec![geraet::KATALOG.start.clone()],
            huellen: Vec::new(),
            aktives_handy: geraet::KATALOG.start.id.clone(),
            apps_gekauft: Vec::new(),
            inventar: Vec::new(),
        }
    }
}

/// Why a request was refused; `text` is shown to the player.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Fehler {
    SchichtLaeuft,
    KeineSchicht,
    JobUnbekannt,
    AnsehenZuNiedrig,
    BesitzVoll,
    BesitzDoppelt,
    #[allow(dead_code)]
    BesitzFehlt,
    KontakteVoll,
    KontaktDoppelt,
    KontaktUnbekannt,
    KontaktNurSpieler,
    InventarVoll,
    #[allow(dead_code)]
    GegenstandFehlt,
    GegenstandUnbekannt,
}

impl Fehler {
    pub fn text(self) -> &'static str {
        match self {
            Fehler::SchichtLaeuft => "Du arbeitest schon",
            Fehler::KeineSchicht => "Du arbeitest gerade nicht",
            Fehler::JobUnbekannt => "Diesen Job gibt es nicht",
            Fehler::AnsehenZuNiedrig => "Dein Ansehen reicht dafür nicht",
            Fehler::BesitzVoll => "Mehr kannst du nicht besitzen",
            Fehler::BesitzDoppelt => "Das gehört dir schon",
            Fehler::BesitzFehlt => "Das gehört dir nicht",
            Fehler::KontakteVoll => "Deine Kontaktliste ist voll",
            Fehler::KontaktDoppelt => "Den Kontakt hast du schon",
            Fehler::KontaktUnbekannt => "Diesen Kontakt gibt es nicht",
            Fehler::KontaktNurSpieler => "Nur Mitspieler kann man selbst speichern",
            Fehler::InventarVoll => "Dafür ist in deinem Inventar kein Platz",
            Fehler::GegenstandFehlt => "Das hast du nicht dabei",
            Fehler::GegenstandUnbekannt => "Diesen Gegenstand gibt es nicht",
        }
    }
}
