//! Driving values of a tuned car, derived from its build plan (`tuning.rs`).

use serde::Serialize;

use super::tuning::{Bauplan, FELGE_ZOLL, HOEHE_MM};

/// Driving values for `CarPhysics` and the battery (`eauto.rs`), as factors of the factory car.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Fahrwerte {
    pub beschleunigung: f64,
    pub hoechst: f64,
    pub bremse: f64,
    pub lenkung: f64,
    pub haftung: f64,
    /// Energy use per metre; above 1 the battery empties faster.
    pub verbrauch: f64,
    pub akku: f64,
    pub ladeleistung: f64,
    /// Body lift in metres (negative = lowered).
    pub hoehe_m: f64,
    /// Rim scale relative to 17 inches.
    pub rad: f64,
}

/// Driving values of a plan. More motors pull harder and drain faster; a bigger battery reaches
/// further but weighs; the suspension, tyres and wing sharpen steering; brakes shorten stops.
pub fn fahrwerte(p: &Bauplan) -> Fahrwerte {
    let gewicht = [1.0, 1.04, 1.08, 1.12][p.akku] * [1.0, 0.95, 0.9][p.leichtbau];
    let leistung = [1.0, 1.35, 1.75, 2.2][p.motor];
    let traktion = [1.0, 1.05, 1.15][p.antrieb] * [1.0, 1.05, 1.12][p.reifen];
    let fluegel = !p.spoiler.is_empty();
    let hoehe_m = HOEHE_MM[p.hoehe] as f64 / 1000.0;
    let rad = FELGE_ZOLL[p.zoll] as f64 / 17.0;
    Fahrwerte {
        beschleunigung: leistung * traktion / gewicht,
        hoechst: [1.0, 1.12, 1.25, 1.38][p.motor] - if fluegel { 0.03 } else { 0.0 },
        bremse: [1.0, 1.25, 1.55][p.bremse] * [1.0, 1.05, 1.15][p.reifen] / gewicht,
        lenkung: [1.0, 1.12, 1.25][p.fahrwerk]
            * [1.0, 1.04, 1.08][p.antrieb]
            * (1.0 - hoehe_m * 2.0)
            * if fluegel { 1.05 } else { 1.0 },
        haftung: traktion,
        verbrauch: [1.0, 1.15, 1.4, 1.75][p.motor]
            * gewicht
            * [1.0, 1.0, 1.06][p.reifen]
            * [1.0, 0.9][p.reku]
            * (1.0 + (rad - 1.0) * 0.3),
        akku: [1.0, 68.0 / 52.0, 85.0 / 52.0, 100.0 / 52.0][p.akku],
        ladeleistung: [1.0, 3.0, 6.0][p.laden],
        hoehe_m,
        rad,
    }
}
