//! The player's own car in the world (Roadmap phase 16): it stays where its owner got out,
//! only the owner gets in, and a tow service brings it back to a kerb spot near home.
//!
//! The car itself is the electric car of `eauto.rs`; this file adds the parking rules the server
//! checks. Positions are xz in m, `yaw` the Godot car yaw.

use super::{Fehler, Leben, eauto, wohnen};

/// Farthest the owner may stand from the car to get in, in m (the game uses 6 m; a little
/// more for the time a report takes).
pub const EINSTEIGEN_M: f64 = 8.0;
/// Farthest a reported parking spot may be from the last known position, in m.
pub const ABSTELLEN_M: f64 = 10.0;
/// Model of the own car (the game's `VehicleModels.PLAYER_TYPE`).
pub const MODELL: &str = "car_jdm_coupe";
/// Price of the tow service in CR.
pub const ABSCHLEPP_PREIS: i64 = 25;
/// Closer than this to the target, towing is pointless, in m.
pub const SCHON_DA_M: f64 = 15.0;

/// A place with facing.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ort {
    pub x: f64,
    pub z: f64,
    pub yaw: f64,
}

fn endlich(o: &Ort) -> bool {
    o.x.is_finite() && o.z.is_finite() && o.yaw.is_finite()
}

fn abstand(a: (f64, f64), b: (f64, f64)) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

/// Within `max` m; false for unusable numbers.
fn nah(a: (f64, f64), b: (f64, f64), max: f64) -> bool {
    abstand(a, b).partial_cmp(&max).is_some_and(|o| o.is_le())
}

fn auto_mut(leben: &mut Leben) -> Result<&mut super::besitz::Fahrzeug, Fehler> {
    leben
        .fahrzeuge
        .iter_mut()
        .find(|f| f.typ == eauto::TYP)
        .ok_or(Fehler::KeinAuto)
}

/// The owner at `bei` gets in: the car must be parked within [`EINSTEIGEN_M`].
pub fn einsteigen(leben: &mut Leben, bei: (f64, f64)) -> Result<(), Fehler> {
    let f = auto_mut(leben)?;
    if !f.abgestellt {
        return Err(Fehler::AutoUnterwegs);
    }
    if !nah((f.x, f.z), bei, EINSTEIGEN_M) {
        return Err(Fehler::AutoZuWeit);
    }
    f.abstellen_aufheben();
    Ok(())
}

/// The owner got out and left the car at `ort`; `zuletzt` is the last position the server
/// accepted (the car must not jump).
pub fn abstellen(leben: &mut Leben, ort: Ort, zuletzt: (f64, f64)) -> Result<(), Fehler> {
    if !endlich(&ort) || !nah((ort.x, ort.z), zuletzt, ABSTELLEN_M) {
        return Err(Fehler::AutoZuWeit);
    }
    let f = auto_mut(leben)?;
    f.setzen(ort);
    Ok(())
}

/// After a join or a lost connection the car stands still: where it was last seen, a new car
/// at `ersatz` (it never stood anywhere). True if something changed.
pub fn sichern(leben: &mut Leben, ersatz: Ort) -> bool {
    let Ok(f) = auto_mut(leben) else {
        return false;
    };
    if f.abgestellt {
        return false;
    }
    let neu = f.x == 0.0 && f.z == 0.0;
    if neu && endlich(&ersatz) {
        f.setzen(ersatz);
    } else {
        f.abgestellt = true;
    }
    true
}

/// The parked car stands where it can't stay (in a house) and comes to `ziel`.
pub fn umsetzen(leben: &mut Leben, ziel: Ort) -> Result<(), Fehler> {
    if !endlich(&ziel) {
        return Err(Fehler::AutoZuWeit);
    }
    let f = auto_mut(leben)?;
    if !f.abgestellt {
        return Err(Fehler::AutoUnterwegs);
    }
    f.setzen(ziel);
    Ok(())
}

/// Where the tow service brings the car: near the own home if there is one, else near `spieler`.
pub fn ziel_bei(leben: &Leben, spieler: (f64, f64)) -> (f64, f64) {
    wohnen::wohnung(leben).map_or(spieler, |w| (w.x, w.z))
}

/// Tows the parked car to `ziel`; `geld` is the cash at hand. Returns the price to book.
pub fn abschleppen(leben: &mut Leben, ziel: Ort, geld: i64) -> Result<i64, Fehler> {
    if leben.ladung.is_some() {
        return Err(Fehler::LaedtSchon);
    }
    if !endlich(&ziel) {
        return Err(Fehler::AutoZuWeit);
    }
    let f = auto_mut(leben)?;
    if !f.abgestellt {
        return Err(Fehler::AutoUnterwegs);
    }
    if abstand((f.x, f.z), (ziel.x, ziel.z)) < SCHON_DA_M {
        return Err(Fehler::AutoSchonDa);
    }
    if geld < ABSCHLEPP_PREIS {
        return Err(Fehler::ZuWenigGeld);
    }
    f.setzen(ziel);
    Ok(ABSCHLEPP_PREIS)
}

impl super::besitz::Fahrzeug {
    fn setzen(&mut self, ort: Ort) {
        self.x = ort.x;
        self.z = ort.z;
        self.yaw = ort.yaw;
        self.abgestellt = true;
    }

    fn abstellen_aufheben(&mut self) {
        self.abgestellt = false;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn leben() -> Leben {
        let mut l = Leben::neu(0);
        eauto::sichern(&mut l, 0);
        l
    }

    fn ort(x: f64, z: f64) -> Ort {
        Ort { x, z, yaw: 1.0 }
    }

    #[test]
    fn a_new_car_gets_its_first_place() {
        let mut l = leben();
        assert!(sichern(&mut l, ort(50.0, 60.0)));
        let f = eauto::auto(&l).unwrap();
        assert_eq!((f.x, f.z, f.yaw, f.abgestellt), (50.0, 60.0, 1.0, true));
        assert!(!sichern(&mut l, ort(0.0, 0.0)), "parked cars stay");
    }

    #[test]
    fn only_a_parked_car_is_put_elsewhere() {
        let mut l = leben();
        let ziel = ort(7.0, 8.0);
        assert_eq!(umsetzen(&mut l, ziel), Err(Fehler::AutoUnterwegs));
        sichern(&mut l, ort(50.0, 60.0));
        assert_eq!(
            umsetzen(&mut l, ort(f64::NAN, 0.0)),
            Err(Fehler::AutoZuWeit)
        );
        assert_eq!(umsetzen(&mut l, ziel), Ok(()));
        let f = eauto::auto(&l).unwrap();
        assert_eq!((f.x, f.z, f.abgestellt), (7.0, 8.0, true));
    }

    #[test]
    fn a_car_left_while_driving_stays_where_it_was_seen() {
        let mut l = leben();
        eauto::fahren(&mut l, 10.0, 30.0, 40.0, 0);
        assert!(sichern(&mut l, ort(1.0, 1.0)));
        let f = eauto::auto(&l).unwrap();
        assert_eq!((f.x, f.z, f.abgestellt), (30.0, 40.0, true));
    }

    #[test]
    fn only_close_by_the_owner_gets_in() {
        let mut l = leben();
        sichern(&mut l, ort(10.0, 10.0));
        assert_eq!(einsteigen(&mut l, (30.0, 10.0)), Err(Fehler::AutoZuWeit));
        assert_eq!(
            einsteigen(&mut l, (f64::NAN, 10.0)),
            Err(Fehler::AutoZuWeit)
        );
        assert_eq!(einsteigen(&mut l, (15.0, 12.0)), Ok(()));
        assert_eq!(einsteigen(&mut l, (15.0, 12.0)), Err(Fehler::AutoUnterwegs));
        assert_eq!(
            einsteigen(&mut Leben::neu(0), (0.0, 0.0)),
            Err(Fehler::KeinAuto)
        );
    }

    #[test]
    fn parking_keeps_place_and_facing_but_no_jumps() {
        let mut l = leben();
        let o = Ort {
            x: 100.0,
            z: 5.0,
            yaw: -2.0,
        };
        assert_eq!(abstellen(&mut l, o, (300.0, 5.0)), Err(Fehler::AutoZuWeit));
        assert_eq!(abstellen(&mut l, o, (104.0, 8.0)), Ok(()));
        let f = eauto::auto(&l).unwrap();
        assert_eq!((f.x, f.z, f.yaw, f.abgestellt), (100.0, 5.0, -2.0, true));
        let bad = Ort {
            yaw: f64::INFINITY,
            ..o
        };
        assert_eq!(
            abstellen(&mut l, bad, (100.0, 5.0)),
            Err(Fehler::AutoZuWeit)
        );
    }

    #[test]
    fn towing_costs_and_needs_a_parked_car() {
        let mut l = leben();
        sichern(&mut l, ort(0.5, 0.5));
        assert_eq!(
            abschleppen(&mut l, ort(5.0, 5.0), 100),
            Err(Fehler::AutoSchonDa)
        );
        assert_eq!(
            abschleppen(&mut l, ort(500.0, 5.0), 10),
            Err(Fehler::ZuWenigGeld)
        );
        assert_eq!(
            abschleppen(&mut l, ort(500.0, 5.0), 100),
            Ok(ABSCHLEPP_PREIS)
        );
        assert_eq!(eauto::auto(&l).unwrap().x, 500.0);
        einsteigen(&mut l, (500.0, 5.0)).unwrap();
        assert_eq!(
            abschleppen(&mut l, ort(0.0, 0.0), 100),
            Err(Fehler::AutoUnterwegs)
        );
    }

    #[test]
    fn the_own_car_has_its_model() {
        let mut l = leben();
        assert_eq!(eauto::auto(&l).unwrap().modell, MODELL);
        l.fahrzeuge[0].modell = super::super::besitz::MODELL_PLATZHALTER.into();
        eauto::sichern(&mut l, 0);
        assert_eq!(
            eauto::auto(&l).unwrap().modell,
            MODELL,
            "old saves get it too"
        );
    }

    #[test]
    fn the_tow_target_is_home_without_one_the_player() {
        let l = leben();
        assert_eq!(ziel_bei(&l, (7.0, 8.0)), (7.0, 8.0));
    }
}
