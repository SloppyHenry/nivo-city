//! Property: real estate and vehicles as entries on the player.

use serde::Serialize;

use super::{Fehler, Leben};

/// Most entries of each kind.
pub const MAX_BESITZ: usize = 32;
/// Model of a vehicle without a real model yet.
pub const MODELL_PLATZHALTER: &str = "platzhalter";

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Immobilie {
    pub id: String,
    pub typ: String,
    pub x: f64,
    pub z: f64,
    pub seit: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Fahrzeug {
    pub id: String,
    pub typ: String,
    pub modell: String,
    pub x: f64,
    pub z: f64,
    pub seit: i64,
    /// Charge in percent, follows `wh` (`eauto.rs`).
    pub akku: i64,
    /// Capacity in Wh, 0 = no battery.
    pub akku_max: i64,
    /// Energy left in Wh.
    pub wh: i64,
    /// Left at `x`, `z`; false while driven or never parked.
    pub abgestellt: bool,
    /// Facing when parked (Godot yaw, radians).
    #[serde(default)]
    pub yaw: f64,
    /// Height (m) where it was left on a level of a car park; `None` on the street.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub hoehe: Option<f64>,
}

/// Something a player can own.
pub trait Besitz: Clone {
    fn id(&self) -> &str;
    fn liste(leben: &mut Leben) -> &mut Vec<Self>;
    /// Marks the time the current owner got it.
    fn seit_setzen(&mut self, jetzt: i64);
}

impl Besitz for Immobilie {
    fn id(&self) -> &str {
        &self.id
    }
    fn liste(leben: &mut Leben) -> &mut Vec<Self> {
        &mut leben.immobilien
    }
    fn seit_setzen(&mut self, jetzt: i64) {
        self.seit = jetzt;
    }
}

impl Besitz for Fahrzeug {
    fn id(&self) -> &str {
        &self.id
    }
    fn liste(leben: &mut Leben) -> &mut Vec<Self> {
        &mut leben.fahrzeuge
    }
    fn seit_setzen(&mut self, jetzt: i64) {
        self.seit = jetzt;
    }
}

fn pruefen<T: Besitz>(liste: &[T], id: &str) -> Result<(), Fehler> {
    if liste.iter().any(|b| b.id() == id) {
        return Err(Fehler::BesitzDoppelt);
    }
    if liste.len() >= MAX_BESITZ {
        return Err(Fehler::BesitzVoll);
    }
    Ok(())
}

/// Adds `stueck` to the player's property.
pub fn erhalten<T: Besitz>(leben: &mut Leben, stueck: T) -> Result<(), Fehler> {
    let liste = T::liste(leben);
    pruefen(liste, stueck.id())?;
    liste.push(stueck);
    Ok(())
}

/// Removes and returns the entry `id`.
pub fn abgeben<T: Besitz>(leben: &mut Leben, id: &str) -> Result<T, Fehler> {
    let liste = T::liste(leben);
    let at = liste.iter().position(|b| b.id() == id);
    Ok(liste.remove(at.ok_or(Fehler::BesitzFehlt)?))
}

/// Moves entry `id` from one player to another; on an error neither changes.
pub fn uebertragen<T: Besitz>(
    von: &mut Leben,
    an: &mut Leben,
    id: &str,
    jetzt: i64,
) -> Result<(), Fehler> {
    pruefen(T::liste(an), id)?;
    let mut stueck: T = abgeben(von, id)?;
    stueck.seit_setzen(jetzt);
    T::liste(an).push(stueck);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rad(id: &str) -> Fahrzeug {
        Fahrzeug {
            id: id.into(),
            typ: "fahrrad".into(),
            modell: MODELL_PLATZHALTER.into(),
            x: 1.0,
            z: 2.0,
            seit: 10,
            akku: 100,
            akku_max: 0,
            wh: 0,
            abgestellt: false,
            yaw: 0.0,
            hoehe: None,
        }
    }

    #[test]
    fn transfer_changes_the_owner_once() {
        let (mut anna, mut ben) = (Leben::neu(0), Leben::neu(0));
        erhalten(&mut anna, rad("rad-1")).unwrap();
        uebertragen::<Fahrzeug>(&mut anna, &mut ben, "rad-1", 50).unwrap();
        assert!(anna.fahrzeuge.is_empty());
        assert_eq!(ben.fahrzeuge.len(), 1);
        assert_eq!(ben.fahrzeuge[0].seit, 50);
        assert_eq!(
            uebertragen::<Fahrzeug>(&mut anna, &mut ben, "rad-1", 60),
            Err(Fehler::BesitzDoppelt)
        );
        assert_eq!(
            abgeben::<Fahrzeug>(&mut anna, "rad-1"),
            Err(Fehler::BesitzFehlt)
        );
    }

    #[test]
    fn a_failed_transfer_changes_nothing() {
        let (mut anna, mut ben) = (Leben::neu(0), Leben::neu(0));
        erhalten(&mut anna, rad("neu")).unwrap();
        for i in 0..MAX_BESITZ {
            erhalten(&mut ben, rad(&i.to_string())).unwrap();
        }
        let before = (anna.clone(), ben.clone());
        assert_eq!(
            uebertragen::<Fahrzeug>(&mut anna, &mut ben, "neu", 5),
            Err(Fehler::BesitzVoll)
        );
        assert_eq!((anna, ben), before);
    }

    #[test]
    fn ids_are_unique_per_player() {
        let mut anna = Leben::neu(0);
        erhalten(&mut anna, rad("a")).unwrap();
        assert_eq!(erhalten(&mut anna, rad("a")), Err(Fehler::BesitzDoppelt));
    }
}
