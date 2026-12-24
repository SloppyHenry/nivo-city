//! The player's electric car: battery, driving, parking and charging (docs/concepts/PHASE4_MOBIL.md).
//!
//! Charging is paid in advance for the energy the player can afford and settled when someone
//! looks, like a shift: what was not charged goes back.

use serde::Serialize;

use super::besitz::{Fahrzeug, MODELL_PLATZHALTER};
use super::{Fehler, Leben};

pub const ID: &str = "eauto";
pub const TYP: &str = "eauto";
/// Capacity in Wh.
pub const AKKU_WH: i64 = 40_000;
/// Use per metre driven in Wh (a full battery lasts 20 km).
pub const VERBRAUCH_WH_M: f64 = 2.0;
/// Charging power in Wh per second (120 kW: empty to full in about 20 minutes).
pub const LEISTUNG_WH_S: i64 = 33;
/// Price in tenths of a CR per kWh (0.6 CR).
pub const PREIS_ZEHNTEL_KWH: i64 = 6;
/// The car must stand this close to the station, in m.
pub const LADE_ABSTAND: f64 = 15.0;
/// Most metres one report may count (against broken clients).
pub const MAX_STRECKE: f64 = 5_000.0;

/// A running charge.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Ladung {
    pub saeule: String,
    pub start: i64,
    pub wh_start: i64,
    /// Charging stops here: full or what was paid.
    pub wh_ziel: i64,
    /// Paid in advance in CR.
    pub bezahlt: i64,
}

/// What a finished charge gives back.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Erstattung {
    pub saeule: String,
    /// CR back to the player.
    pub betrag: i64,
    pub wh: i64,
    pub kosten: i64,
}

/// A station as the server knows it.
pub struct Ort<'a> {
    pub id: &'a str,
    pub x: f64,
    pub z: f64,
}

/// Price in CR for `wh`, rounded up.
pub fn preis(wh: i64) -> i64 {
    (wh.max(0) * PREIS_ZEHNTEL_KWH + 9_999) / 10_000
}

fn neu(jetzt: i64) -> Fahrzeug {
    Fahrzeug {
        id: ID.to_string(),
        typ: TYP.to_string(),
        modell: super::eigenes_auto::MODELL.to_string(),
        x: 0.0,
        z: 0.0,
        seit: jetzt,
        akku: 100,
        akku_max: AKKU_WH,
        wh: AKKU_WH,
        abgestellt: false,
        yaw: 0.0,
        hoehe: None,
    }
}

/// Gives the starting car to a life without one.
pub fn sichern(leben: &mut Leben, jetzt: i64) {
    if !leben.fahrzeuge.iter().any(|f| f.typ == TYP) {
        leben.fahrzeuge.insert(0, neu(jetzt));
    }
    // Older cars got the placeholder; they are the own car model (phase 16).
    if let Some(f) = auto_mut(leben)
        && f.modell == MODELL_PLATZHALTER
    {
        f.modell = super::eigenes_auto::MODELL.to_string();
    }
}

pub fn auto(leben: &Leben) -> Option<&Fahrzeug> {
    leben.fahrzeuge.iter().find(|f| f.typ == TYP)
}

fn auto_mut(leben: &mut Leben) -> Option<&mut Fahrzeug> {
    leben.fahrzeuge.iter_mut().find(|f| f.typ == TYP)
}

fn setzen(f: &mut Fahrzeug, wh: i64) {
    f.wh = wh.clamp(0, f.akku_max);
    f.akku = if f.akku_max > 0 {
        f.wh * 100 / f.akku_max
    } else {
        0
    };
}

/// Range left in m.
pub fn reichweite(f: &Fahrzeug) -> i64 {
    (f.wh as f64 / VERBRAUCH_WH_M) as i64
}

/// Settles a running charge; `ende` stops it even if it is not done.
pub fn abrechnen(leben: &mut Leben, jetzt: i64, ende: bool) -> Option<Erstattung> {
    let l = leben.ladung.clone()?;
    let dauer = jetzt.saturating_sub(l.start).max(0);
    let geladen = (l.wh_start + LEISTUNG_WH_S.saturating_mul(dauer)).min(l.wh_ziel);
    let Some(f) = auto_mut(leben) else {
        leben.ladung = None;
        return Some(Erstattung {
            saeule: l.saeule,
            betrag: l.bezahlt,
            wh: 0,
            kosten: 0,
        });
    };
    setzen(f, geladen.max(f.wh.min(l.wh_ziel)));
    if !ende && geladen < l.wh_ziel {
        return None;
    }
    leben.ladung = None;
    let wh = (geladen - l.wh_start).max(0);
    let kosten = preis(wh).min(l.bezahlt);
    Some(Erstattung {
        saeule: l.saeule,
        betrag: l.bezahlt - kosten,
        wh,
        kosten,
    })
}

/// Starts charging at `saeule`; `geld` is what the player can pay. Returns the price paid now.
pub fn laden_starten(
    leben: &mut Leben,
    saeule: &Ort,
    geld: i64,
    jetzt: i64,
) -> Result<i64, Fehler> {
    if leben.ladung.is_some() {
        return Err(Fehler::LaedtSchon);
    }
    let f = auto(leben).ok_or(Fehler::KeinAuto)?;
    if !f.abgestellt || (f.x - saeule.x).hypot(f.z - saeule.z) > LADE_ABSTAND {
        return Err(Fehler::AutoNichtDa);
    }
    if f.wh >= f.akku_max {
        return Err(Fehler::AkkuVoll);
    }
    // Most Wh the money buys, kept a whole price below what is there.
    let leistbar = geld.max(0).saturating_mul(10_000) / PREIS_ZEHNTEL_KWH;
    let ziel = f.akku_max.min(f.wh.saturating_add(leistbar));
    let bezahlt = preis(ziel - f.wh);
    if ziel <= f.wh || bezahlt == 0 && ziel - f.wh < 1 {
        return Err(Fehler::ZuWenigGeld);
    }
    let wh_start = f.wh;
    leben.ladung = Some(Ladung {
        saeule: saeule.id.to_string(),
        start: jetzt,
        wh_start,
        wh_ziel: ziel,
        bezahlt,
    });
    Ok(bezahlt)
}

pub fn laden_beenden(leben: &mut Leben, jetzt: i64) -> Result<Erstattung, Fehler> {
    if leben.ladung.is_none() {
        return Err(Fehler::LaedtNicht);
    }
    abrechnen(leben, jetzt, true).ok_or(Fehler::LaedtNicht)
}

/// `meter` driven, now at (x, z). Ends a charge first: the car leaves the station.
pub fn fahren(leben: &mut Leben, meter: f64, x: f64, z: f64, jetzt: i64) -> Option<Erstattung> {
    let erstattung = if leben.ladung.is_some() && meter > 0.0 {
        abrechnen(leben, jetzt, true)
    } else {
        None
    };
    if let Some(f) = auto_mut(leben) {
        let m = if meter.is_finite() {
            meter.clamp(0.0, MAX_STRECKE)
        } else {
            0.0
        };
        let wh = f.wh - (m * VERBRAUCH_WH_M).round() as i64;
        setzen(f, wh);
        f.abgestellt = false;
        f.x = x;
        f.z = z;
    }
    erstattung
}

/// Leaves the car at (x, z).
pub fn abstellen(leben: &mut Leben, x: f64, z: f64) {
    if let Some(f) = auto_mut(leben) {
        f.abgestellt = true;
        f.x = x;
        f.z = z;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const S: Ort = Ort {
        id: "s1",
        x: 100.0,
        z: 0.0,
    };

    /// Drives `meter` in reports of at most [`MAX_STRECKE`].
    fn weit(l: &mut Leben, meter: f64) {
        let mut rest = meter;
        while rest > 0.0 {
            fahren(l, rest.min(MAX_STRECKE), 0.0, 0.0, 0);
            rest -= MAX_STRECKE;
        }
    }

    fn leben() -> Leben {
        let mut l = Leben::neu(0);
        sichern(&mut l, 0);
        l
    }

    #[test]
    fn everyone_gets_a_full_car_once() {
        let mut l = leben();
        sichern(&mut l, 5);
        assert_eq!(l.fahrzeuge.len(), 1);
        let f = auto(&l).unwrap();
        assert_eq!((f.akku, f.wh, reichweite(f)), (100, AKKU_WH, 20_000));
    }

    #[test]
    fn driving_uses_the_battery_down_to_empty() {
        let mut l = leben();
        fahren(&mut l, 5_000.0, 1.0, 2.0, 0);
        assert_eq!(auto(&l).unwrap().akku, 75);
        for _ in 0..5 {
            fahren(&mut l, 5_000.0, 1.0, 2.0, 0);
        }
        let f = auto(&l).unwrap();
        assert_eq!((f.wh, f.akku, f.x, f.abgestellt), (0, 0, 1.0, false));
        fahren(&mut l, f64::NAN, 0.0, 0.0, 0);
        assert_eq!(auto(&l).unwrap().wh, 0);
    }

    #[test]
    fn charging_needs_the_car_at_the_station() {
        let mut l = leben();
        weit(&mut l, 10_000.0);
        assert_eq!(laden_starten(&mut l, &S, 100, 0), Err(Fehler::AutoNichtDa));
        abstellen(&mut l, 0.0, 0.0);
        assert_eq!(laden_starten(&mut l, &S, 100, 0), Err(Fehler::AutoNichtDa));
        abstellen(&mut l, 95.0, 5.0);
        assert_eq!(laden_starten(&mut l, &S, 100, 0), Ok(12));
        assert_eq!(laden_starten(&mut l, &S, 100, 0), Err(Fehler::LaedtSchon));
    }

    #[test]
    fn a_full_charge_settles_by_itself() {
        let mut l = leben();
        weit(&mut l, 10_000.0);
        abstellen(&mut l, 100.0, 0.0);
        let paid = laden_starten(&mut l, &S, 1_000, 0).unwrap();
        assert_eq!(paid, 12);
        assert_eq!(abrechnen(&mut l, 300, false), None);
        assert_eq!(auto(&l).unwrap().wh, 20_000 + 300 * 33);
        let done = abrechnen(&mut l, 10_000, false).unwrap();
        assert_eq!((done.betrag, done.wh, done.kosten), (0, 20_000, 12));
        assert_eq!(auto(&l).unwrap().akku, 100);
        assert!(l.ladung.is_none());
    }

    #[test]
    fn stopping_early_gives_money_back() {
        let mut l = leben();
        weit(&mut l, 20_000.0);
        abstellen(&mut l, 100.0, 0.0);
        assert_eq!(laden_starten(&mut l, &S, 1_000, 0), Ok(24));
        let back = laden_beenden(&mut l, 100).unwrap();
        assert_eq!((back.wh, back.kosten, back.betrag), (3_300, 2, 22));
        assert_eq!(laden_beenden(&mut l, 200), Err(Fehler::LaedtNicht));
    }

    #[test]
    fn little_money_charges_little() {
        let mut l = leben();
        weit(&mut l, 20_000.0);
        abstellen(&mut l, 100.0, 0.0);
        assert_eq!(laden_starten(&mut l, &S, 0, 0), Err(Fehler::ZuWenigGeld));
        assert_eq!(laden_starten(&mut l, &S, 3, 0), Ok(3));
        assert_eq!(l.ladung.as_ref().unwrap().wh_ziel, 5_000);
    }

    #[test]
    fn driving_away_stops_the_charge() {
        let mut l = leben();
        weit(&mut l, 10_000.0);
        abstellen(&mut l, 100.0, 0.0);
        laden_starten(&mut l, &S, 100, 0).unwrap();
        let back = fahren(&mut l, 10.0, 110.0, 0.0, 60).unwrap();
        assert_eq!(back.wh, 1_980);
        assert!(l.ladung.is_none());
        assert_eq!(auto(&l).unwrap().wh, 20_000 + 1_980 - 20);
    }

    #[test]
    fn prices_round_up() {
        assert_eq!(
            (preis(0), preis(1), preis(1_000), preis(40_000)),
            (0, 1, 1, 24)
        );
    }
}
