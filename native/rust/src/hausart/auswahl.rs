//! Different shops in houses of the same model: which business and which name stands where.
//!
//! Only the place decides, so game, server and editor agree without storing anything. A
//! business chosen in the map stays when the house is moved; only its name may change then.

use super::{Name, Standard, Wunsch, geschaefte};
use crate::sim::crowd_traits::hash as mischen;

/// Salts, so that business and name do not depend on each other.
const GESCHAEFT: u64 = 0x6a5d;
const NAME: u64 = 0x91c3;

impl Standard {
    /// The standard of the house `modell` ("group/model@x,z"); without a place, or for models
    /// without a choice, the one of the model.
    pub(super) fn am_ort(&self, modell: &str, wunsch: &Wunsch) -> Standard {
        let Some(ort) = ort(modell).filter(|_| !self.auswahl.is_empty()) else {
            return self.clone();
        };
        let gewollt = wunsch.geschaeft.as_ref();
        let art = match gewollt.filter(|g| geschaefte().contains_key(*g)) {
            Some(g) if *g == self.geschaeft || self.auswahl.contains(g) => g,
            // Something else was chosen in the map: it brings its own lettering.
            Some(_) => return self.clone(),
            None => self.gewaehlt(ort),
        };
        self.mit_namen(art, ort)
    }

    /// Own business and the further ones in equal shares.
    fn gewaehlt(&self, ort: u64) -> &String {
        let n = waehlen(ort, GESCHAEFT, self.auswahl.len() + 1);
        n.checked_sub(1)
            .map_or(&self.geschaeft, |i| &self.auswahl[i])
    }

    /// The standard with business `art` and one of its names; the name of the model itself
    /// belongs to its own business.
    fn mit_namen(&self, art: &str, ort: u64) -> Standard {
        let eigen = Name {
            de: self.de.clone(),
            en: self.en.clone(),
            farbe: self.farbe.clone(),
        };
        let weitere = geschaefte().get(art).map(|g| g.namen.as_slice());
        let namen: Vec<&Name> = (art == self.geschaeft)
            .then_some(&eigen)
            .into_iter()
            .chain(weitere.unwrap_or_default())
            .collect();
        let Some(name) = namen.get(waehlen(ort, NAME, namen.len().max(1))) else {
            return self.clone();
        };
        Standard {
            geschaeft: art.to_string(),
            de: name.de.clone(),
            en: name.en.clone(),
            farbe: name.farbe.clone(),
            ..self.clone()
        }
    }
}

/// The place in whole meters as one number.
fn ort(modell: &str) -> Option<u64> {
    let (x, z) = modell.split_once('@')?.1.split_once(',')?;
    let zahl = |t: &str| t.trim().parse::<i32>().ok();
    let (x, z) = (zahl(x)?, zahl(z)?);
    Some(u64::from(x.cast_unsigned()) << 32 | u64::from(z.cast_unsigned()))
}

fn waehlen(ort: u64, salz: u64, anzahl: usize) -> usize {
    (mischen(ort, salz) % anzahl as u64) as usize
}
