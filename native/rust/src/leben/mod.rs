//! A player's life: reputation, property, jobs, contacts and inventory (docs/concepts/PHASE0_SYSTEMS.md).
//!
//! Pure logic without Godot types, checked with `cargo test`. Times are Unix seconds handed in
//! by the caller, so nothing ticks: progress is settled when someone looks. The Godot binding
//! lives in `node.rs`.

mod abloesung;
// Removing and transferring property is only used by tests until shops exist.
#[allow(dead_code)]
pub mod besitz;
pub mod beziehung;
mod beziehung_node;
pub mod eauto;
pub mod eigenes_auto;
mod eigenes_auto_node;
pub mod eigentum;
pub mod einpassen;
pub mod einrichtung;
mod einrichtung_auf;
mod einrichtung_bereiche;
pub mod einrichtung_besuch;
mod einrichtung_buchung;
pub mod einrichtung_decke;
mod einrichtung_fenster;
mod einrichtung_flaechen;
pub mod einrichtung_haustier;
mod einrichtung_lager;
pub mod einrichtung_licht;
mod einrichtung_motiv;
#[cfg(test)]
mod einrichtung_motiv_tests;
mod einrichtung_node;
pub mod einrichtung_nutzung;
mod einrichtung_ort;
pub mod einrichtung_pakete;
pub mod einrichtung_probe;
pub mod einrichtung_richtung;
pub mod einrichtung_sammeln;
pub mod einrichtung_schlaf;
pub mod einrichtung_teile;
pub mod einrichtung_vorlage;
pub mod einrichtung_vorlagen_akt;
pub mod einrichtung_wert;
pub mod einrichtung_ziele;
mod einrichtung_zuschnitt;
// Handing out devices and cases is only used by tests until shops exist.
pub mod auto_musik;
#[allow(dead_code)]
pub mod geraet;
pub mod geschaeft;
mod geschaeft_figur;
pub mod geschaeft_kasse;
mod geschaeft_node;
pub(crate) mod geschaeft_offen;
pub mod geschaeft_ort;
#[cfg(test)]
mod geschaeft_tests;
mod geschaeft_theken;
pub mod handy;
pub mod hausraeume;
pub mod haustier;
pub mod haustier_aktion;
pub mod haustier_handy;
mod haustier_node;
pub mod inventar;
pub mod jobs;
pub mod kontakte;
pub mod laden;
pub mod lesen;
pub mod markt;
mod markt_node;
pub mod minispiel;
pub mod moebel_angebot;
pub mod moebel_katalog;
pub mod moebel_lager;
pub mod musik;
mod musik_node;
pub(super) mod node;
pub mod npc_auftrag;
pub mod post;
mod post_node;
mod praesenz;
pub mod ruf;
pub mod tuerschloss;
mod tuerschloss_node;
#[cfg(test)]
mod tuerschloss_tests;
pub mod tuning;
mod tuning_fahrwerte;
pub mod tuning_garage;
mod tuning_node;
pub mod tuning_teile;
pub mod tuning_vinyl;
pub mod umbau;
mod umbau_raeume;
mod umbau_tueren;
pub mod umzug;
pub mod weltspeicher;
pub mod wohnen;
pub mod wohnung_handy;
pub mod wohnung_raum;
pub mod wohnung_waende;

use serde::Serialize;

use besitz::{Fahrzeug, Immobilie};
use geraet::{Geraet, Huelle};
use inventar::Posten;
use jobs::Schicht;
use kontakte::Kontakt;
use minispiel::Minispiel;
use npc_auftrag::NpcAuftrag;
use ruf::Ruf;

/// The player section `leben`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Leben {
    pub ruf: Ruf,
    pub immobilien: Vec<Immobilie>,
    pub fahrzeuge: Vec<Fahrzeug>,
    /// Bought apartments (`eigentum.rs`).
    pub eigentum: Vec<eigentum::Eigentum>,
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
    /// The taken NPC order (`npc_auftrag.rs`).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub npc_auftrag: Option<NpcAuftrag>,
    /// The current or last mini-game round (`minispiel.rs`).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub minispiel: Option<Minispiel>,
    /// The running charge of the electric car (`eauto.rs`).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ladung: Option<eauto::Ladung>,
    /// Owned unique goods from shops: clothes and records (`geschaeft.rs`).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub sammlung: Vec<String>,
    /// Rest bonus after sleeping at home (`einrichtung_wert::erholung`): more pay until `bis`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub erholung: Option<jobs::Erholung>,
}

impl Leben {
    /// The life of a new player at time `jetzt`.
    pub fn neu(jetzt: i64) -> Leben {
        Leben {
            ruf: Ruf::default(),
            immobilien: Vec::new(),
            fahrzeuge: Vec::new(),
            eigentum: Vec::new(),
            schicht: None,
            kontakte: kontakte::start_kontakte(jetzt),
            handys: vec![geraet::KATALOG.start.clone()],
            huellen: Vec::new(),
            aktives_handy: geraet::KATALOG.start.id.clone(),
            apps_gekauft: Vec::new(),
            inventar: Vec::new(),
            npc_auftrag: None,
            minispiel: None,
            ladung: None,
            sammlung: Vec::new(),
            erholung: None,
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
    GegenstandFehlt,
    GegenstandUnbekannt,
    GegenstandNichtVerkaeuflich,
    GegenstandOhneNutzen,
    AuftragLaeuft,
    KeinAuftrag,
    AuftragUnbekannt,
    MinispielFalsch,
    RundenVorbei,
    KeinMinispiel,
    KeinAuto,
    AutoNichtDa,
    AkkuVoll,
    LaedtSchon,
    LaedtNicht,
    ZuWenigGeld,
    SaeuleUnbekannt,
    WohnungUnbekannt,
    WohnungVermietet,
    WohnungSchonFrei,
    WohnungNichtZuVerkaufen,
    AutoZuWeit,
    AutoUnterwegs,
    AutoSchonDa,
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
            Fehler::GegenstandNichtVerkaeuflich => "Diesen Gegenstand kannst du nicht verkaufen",
            Fehler::GegenstandOhneNutzen => "Damit kannst du gerade nichts anfangen",
            Fehler::AuftragLaeuft => "Du hast schon einen Auftrag",
            Fehler::KeinAuftrag => "Du hast gerade keinen Auftrag",
            Fehler::AuftragUnbekannt => "Diesen Auftrag gibt es hier nicht",
            Fehler::MinispielFalsch => "Das gibt es bei dieser Arbeit nicht",
            Fehler::RundenVorbei => "Für diese Schicht ist genug gespielt",
            Fehler::KeinMinispiel => "Gerade läuft keine Runde",
            Fehler::KeinAuto => "Du hast kein E-Auto",
            Fehler::AutoNichtDa => "Dein Auto steht nicht an dieser Säule",
            Fehler::AkkuVoll => "Der Akku ist schon voll",
            Fehler::LaedtSchon => "Dein Auto lädt schon",
            Fehler::LaedtNicht => "Dein Auto lädt gerade nicht",
            Fehler::ZuWenigGeld => "Dafür reicht dein Bargeld nicht",
            Fehler::SaeuleUnbekannt => "Diese Ladesäule gibt es nicht",
            Fehler::WohnungUnbekannt => "Diese Wohnung gibt es nicht",
            Fehler::WohnungVermietet => "Die Wohnung ist schon vermietet",
            Fehler::WohnungSchonFrei => "Die Wohnung ist schon frei",
            Fehler::WohnungNichtZuVerkaufen => {
                "Der Eigentümer wohnt selbst darin und verkauft nicht"
            }
            Fehler::AutoZuWeit => "Dein Auto steht nicht hier",
            Fehler::AutoUnterwegs => "Dein Auto ist gerade unterwegs",
            Fehler::AutoSchonDa => "Dein Auto steht schon dort",
        }
    }
}
