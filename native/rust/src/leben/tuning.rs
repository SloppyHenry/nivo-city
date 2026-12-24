//! Car tuning: the build plan of an owned car, its prices and the driving values it gives.
//!
//! Pure logic without Godot types (`cargo test`). The server checks every purchase here and
//! sends the stored plan to all players, so everyone sees the same car. The game derives the
//! car physics from [`fahrwerte`], never from its own numbers.

use serde::{Deserialize, Serialize};

use super::tuning_garage;

/// Longest licence plate text.
pub const KENNZEICHEN_MAX: usize = 8;
/// Ride height steps in millimetres (index into this list is stored).
pub const HOEHE_MM: [i64; 8] = [-40, -30, -20, -10, 0, 10, 20, 30];
/// Lowest height without coilover suspension (index into [`HOEHE_MM`]).
const HOEHE_MIN_OHNE_GEWINDE: usize = 2;
/// Rim sizes in inches.
pub const FELGE_ZOLL: [i64; 6] = [16, 17, 18, 19, 20, 21];

/// Price lists per option slot; index 0 is the factory part and free.
pub const AKKU: [i64; 4] = [0, 4500, 9000, 16000];
pub const MOTOR: [i64; 4] = [0, 5200, 11000, 19000];
pub const ANTRIEB: [i64; 3] = [0, 2500, 6000];
pub const REKU: [i64; 2] = [0, 1800];
pub const LADEN: [i64; 3] = [0, 2200, 5200];
pub const FAHRWERK: [i64; 3] = [0, 2400, 4200];
pub const BREMSE: [i64; 3] = [0, 2000, 5500];
pub const REIFEN: [i64; 3] = [0, 600, 2100];
pub const LEICHTBAU: [i64; 3] = [0, 2800, 6400];
pub const FINISH: [i64; 4] = [0, 300, 900, 1600];
pub const TOENUNG: [i64; 3] = [0, 200, 400];
pub const SOUND: [i64; 5] = [0, 500, 500, 700, 300];
pub const HUPE: [i64; 3] = [0, 200, 600];
pub const LACK_PREIS: i64 = 800;
pub const FARBE_PREIS: i64 = 350;
pub const LICHT_PREIS: i64 = 400;
pub const UNTERBODEN_PREIS: i64 = 900;
pub const FELGE_PRO_ZOLL: i64 = 250;
pub const HOEHE_PRO_STUFE: i64 = 300;
/// Price of a mounted body part (spoiler, bumper, skirts, rims), by part id prefix;
/// the first match counts.
const TEIL_PREISE: [(&str, i64); 19] = [
    ("nc_dachhutze_", 1100),
    ("nc_kotfluegel_", 1900),
    ("nc_rueck_", 800),
    ("nc_koffer_", 2200),
    ("part_nos_", 2600),
    ("nc_haube_carbon", 2300),
    ("nc_haube_", 1700),
    ("part_spoiler_lip", 700),
    ("part_spoiler", 2400),
    ("nc_heck_", 1400),
    ("nc_dach_", 1200),
    ("part_bumper_f_", 1800),
    ("nc_front_", 1500),
    ("nc_heckschuerze_", 1300),
    ("nc_schweller_", 1100),
    ("part_sideskirt_", 1600),
    ("part_wheel_", 1500),
    ("nc_felge_", 1300),
    ("part_roofscoop_", 900),
];

/// The tuned state of one car. Colours are `#rrggbb`, `""` means factory or off.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Bauplan {
    /// Vehicle type (`tuning_garage.rs`); `""` = the first car of every player.
    pub modell: String,
    pub lack: String,
    pub finish: usize,
    pub vinyl: usize,
    pub vinyl_farbe: String,
    pub felge: String,
    pub felge_farbe: String,
    #[serde(default = "werk_zoll")]
    pub zoll: usize,
    pub spoiler: String,
    pub bumper_vorn: String,
    pub bumper_hinten: String,
    pub schweller: String,
    pub dachhutze: String,
    pub haube: String,
    pub kotfluegel: String,
    pub ruecklicht: String,
    pub kofferraum: String,
    pub licht: String,
    pub unterboden: String,
    pub toenung: usize,
    pub kennzeichen: String,
    pub akku: usize,
    pub motor: usize,
    pub antrieb: usize,
    pub reku: usize,
    pub laden: usize,
    pub fahrwerk: usize,
    #[serde(default = "werk_hoehe")]
    pub hoehe: usize,
    pub bremse: usize,
    pub reifen: usize,
    pub leichtbau: usize,
    pub sound: usize,
    pub hupe: usize,
}

fn werk_zoll() -> usize {
    1
}

fn werk_hoehe() -> usize {
    4
}

impl Bauplan {
    /// The factory state: 17-inch rims (index 1), normal height (index 4).
    pub fn werk() -> Bauplan {
        Bauplan {
            zoll: 1,
            hoehe: 4,
            ..Bauplan::default()
        }
    }
}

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

/// Why a plan was refused.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ungueltig {
    Wert,
    Farbe,
    Kennzeichen,
    Teil,
    ZuTiefOhneGewinde,
    Modell,
}

fn farbe_ok(farbe: &str) -> bool {
    farbe.is_empty()
        || (farbe.len() == 7
            && farbe.starts_with('#')
            && farbe[1..].chars().all(|c| c.is_ascii_hexdigit()))
}

fn teil_ok(id: &str, prefixe: &[&str]) -> bool {
    id.is_empty()
        || (id.len() <= 40
            && prefixe.iter().any(|p| id.starts_with(p))
            && id
                .chars()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_'))
}

/// Checks ranges, colours, plate text and part ids.
pub fn pruefen(p: &Bauplan) -> Result<(), Ungueltig> {
    let stufen = [
        (p.finish, FINISH.len()),
        (p.vinyl, 6),
        (p.zoll, FELGE_ZOLL.len()),
        (p.toenung, TOENUNG.len()),
        (p.akku, AKKU.len()),
        (p.motor, MOTOR.len()),
        (p.antrieb, ANTRIEB.len()),
        (p.reku, REKU.len()),
        (p.laden, LADEN.len()),
        (p.fahrwerk, FAHRWERK.len()),
        (p.hoehe, HOEHE_MM.len()),
        (p.bremse, BREMSE.len()),
        (p.reifen, REIFEN.len()),
        (p.leichtbau, LEICHTBAU.len()),
        (p.sound, SOUND.len()),
        (p.hupe, HUPE.len()),
    ];
    if stufen.iter().any(|(wert, anzahl)| wert >= anzahl) {
        return Err(Ungueltig::Wert);
    }
    if ![
        &p.lack,
        &p.vinyl_farbe,
        &p.felge_farbe,
        &p.licht,
        &p.unterboden,
    ]
    .iter()
    .all(|f| farbe_ok(f))
    {
        return Err(Ungueltig::Farbe);
    }
    let schild_ok = p.kennzeichen.chars().count() <= KENNZEICHEN_MAX
        && p.kennzeichen
            .chars()
            .all(|c| c.is_ascii_uppercase() || c.is_ascii_digit() || " -·ÄÖÜ".contains(c));
    if !schild_ok {
        return Err(Ungueltig::Kennzeichen);
    }
    if tuning_garage::preis(&p.modell).is_none() {
        return Err(Ungueltig::Modell);
    }
    let teile = [
        (&p.felge, &["part_wheel_", "nc_felge_"][..]),
        (&p.spoiler, &["part_spoiler_", "nc_heck_", "nc_dach_"][..]),
        (&p.bumper_vorn, &["part_bumper_f_", "nc_front_"][..]),
        (&p.bumper_hinten, &["nc_heckschuerze_"][..]),
        (&p.schweller, &["nc_schweller_", "part_sideskirt_"][..]),
        (&p.dachhutze, &["part_roofscoop_", "nc_dachhutze_"][..]),
        (&p.haube, &["nc_haube_"][..]),
        (&p.kotfluegel, &["nc_kotfluegel_"][..]),
        (&p.ruecklicht, &["nc_rueck_"][..]),
        (&p.kofferraum, &["nc_koffer_", "part_nos_"][..]),
    ];
    if !teile.iter().all(|(id, prefixe)| teil_ok(id, prefixe)) {
        return Err(Ungueltig::Teil);
    }
    if p.hoehe < HOEHE_MIN_OHNE_GEWINDE && p.fahrwerk < 2 {
        return Err(Ungueltig::ZuTiefOhneGewinde);
    }
    Ok(())
}

fn teil_preis(id: &str) -> i64 {
    TEIL_PREISE
        .iter()
        .find(|(p, _)| id.starts_with(p))
        .map_or(0, |(_, preis)| *preis)
}

/// What changing `alt` into `neu` costs. Factory parts and the plate text are free.
pub fn kosten(alt: &Bauplan, neu: &Bauplan) -> i64 {
    let stufe = |a: usize, b: usize, liste: &[i64]| if a == b { 0 } else { liste[b] };
    let farbe = |a: &str, b: &str, preis: i64| if a == b { 0 } else { preis };
    let teil = |a: &str, b: &str| if a == b { 0 } else { teil_preis(b) };
    let schritte = |a: usize, b: usize| (a as i64 - b as i64).abs();
    stufe(alt.finish, neu.finish, &FINISH)
        + stufe(alt.toenung, neu.toenung, &TOENUNG)
        + stufe(alt.akku, neu.akku, &AKKU)
        + stufe(alt.motor, neu.motor, &MOTOR)
        + stufe(alt.antrieb, neu.antrieb, &ANTRIEB)
        + stufe(alt.reku, neu.reku, &REKU)
        + stufe(alt.laden, neu.laden, &LADEN)
        + stufe(alt.fahrwerk, neu.fahrwerk, &FAHRWERK)
        + stufe(alt.bremse, neu.bremse, &BREMSE)
        + stufe(alt.reifen, neu.reifen, &REIFEN)
        + stufe(alt.leichtbau, neu.leichtbau, &LEICHTBAU)
        + stufe(alt.sound, neu.sound, &SOUND)
        + stufe(alt.hupe, neu.hupe, &HUPE)
        + if alt.vinyl == neu.vinyl {
            0
        } else {
            [0, 600, 900, 1400, 500, 1100][neu.vinyl]
        }
        + farbe(&alt.lack, &neu.lack, LACK_PREIS)
        + farbe(&alt.vinyl_farbe, &neu.vinyl_farbe, FARBE_PREIS)
        + farbe(&alt.felge_farbe, &neu.felge_farbe, FARBE_PREIS)
        + farbe(&alt.licht, &neu.licht, LICHT_PREIS)
        + farbe(&alt.unterboden, &neu.unterboden, UNTERBODEN_PREIS)
        + teil(&alt.felge, &neu.felge)
        + teil(&alt.spoiler, &neu.spoiler)
        + teil(&alt.bumper_vorn, &neu.bumper_vorn)
        + teil(&alt.bumper_hinten, &neu.bumper_hinten)
        + teil(&alt.schweller, &neu.schweller)
        + teil(&alt.dachhutze, &neu.dachhutze)
        + teil(&alt.haube, &neu.haube)
        + teil(&alt.kotfluegel, &neu.kotfluegel)
        + teil(&alt.ruecklicht, &neu.ruecklicht)
        + teil(&alt.kofferraum, &neu.kofferraum)
        + schritte(alt.zoll, neu.zoll) * FELGE_PRO_ZOLL
        + schritte(alt.hoehe, neu.hoehe) * HOEHE_PRO_STUFE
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

#[cfg(test)]
#[path = "tuning_tests.rs"]
mod tests;
