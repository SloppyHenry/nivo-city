//! The live shop on the server: stock per compartment, what every customer carries, who
//! stands at which till and in which fitting room. Nothing of it is saved: a restart puts all
//! goods back.
//!
//! A piece belongs to exactly one customer from the moment it is taken. Goods only change
//! hands at the till. Whoever leaves the sales area with unpaid goods sets off the alarm: the
//! goods go back on the shelf, there is no fine.

use std::collections::{BTreeMap, HashMap};

use super::absage::{Absage, Wer};
use super::kunde::{self, Bon, Kunde, Stueck, Wo};
use super::plan::{Fach, Plan, ware};
use crate::leben::geschaeft::{Art, kaufen_bei, offen};
use crate::leben::geschaeft_kasse::Kasse;

/// A sold piece is back on the shelf after this time (s).
pub const NACHFUELLEN_S: f64 = 40.0;
/// How far one may reach (m); the client offers less, the rest covers late positions.
pub const REICHWEITE: f64 = 2.8;
const REICHWEITE_THEKE: f64 = 4.2;

/// One shop with its customers.
pub struct Laden {
    pub plan: Plan,
    art: &'static Art,
    /// Sold pieces per compartment and when the next one is refilled.
    pub(super) verkauft: HashMap<usize, (usize, f64)>,
    pub(super) kunden: BTreeMap<String, Kunde>,
    pub(super) geaendert: bool,
}

impl Laden {
    pub fn neu(plan: Plan, art: &'static Art) -> Self {
        Laden {
            plan,
            art,
            verkauft: HashMap::new(),
            kunden: BTreeMap::new(),
            geaendert: false,
        }
    }

    #[cfg(test)]
    pub fn kunde(&self, id: &str) -> Option<&Kunde> {
        self.kunden.get(id)
    }

    /// Pieces standing in compartment `i` right now.
    pub fn bestand(&self, i: usize) -> usize {
        let Some(f) = self.plan.faecher.get(i) else {
            return 0;
        };
        if f.art == "schau" {
            return f.platz;
        }
        let weg = self.verkauft.get(&i).map_or(0, |v| v.0);
        let getragen = self.kunden.values().flat_map(|k| &k.stuecke);
        let getragen = getragen.filter(|s| s.fach == i).count();
        f.platz.saturating_sub(weg + getragen)
    }

    fn da(&mut self, wer: &Wer) -> &mut Kunde {
        self.geaendert = true;
        let k = self.kunden.entry(wer.id.to_string()).or_default();
        k.zuletzt = wer.zeit;
        k
    }

    fn nur_offen(&self, wer: &Wer) -> Result<(), Absage> {
        if offen(self.art, wer.kasse.stunde) {
            return Ok(());
        }
        let (a, b) = (self.art.oeffnet as i64, self.art.schliesst as i64);
        Err(Absage::Geschlossen(a, b))
    }

    /// Takes a basket or cart, or puts the empty one back.
    pub fn korb(&mut self, wer: &Wer) -> Result<(), Absage> {
        self.nur_offen(wer)?;
        let koerbe = &self.plan.koerbe;
        if !koerbe.iter().any(|k| wer.nah(k[0], k[1], REICHWEITE)) {
            return Err(Absage::ZuWeit);
        }
        let neu = self.art.koerbe.clone();
        let k = self.da(wer);
        if k.korb.is_empty() {
            k.korb = neu;
        } else if k.stuecke.is_empty() {
            k.korb.clear();
        } else {
            return Err(Absage::ErstLeeren);
        }
        Ok(())
    }

    /// Takes a piece out of compartment `i`; at the counter the staff puts it down there.
    pub fn nehmen(&mut self, wer: &Wer, i: usize) -> Result<(), Absage> {
        self.nur_offen(wer)?;
        let fach = self.plan.faecher.get(i).ok_or(Absage::GibtEsNicht)?.clone();
        let w = ware(self.art, &fach.ware).ok_or(Absage::GibtEsNicht)?;
        if !erreichbar(wer, &fach) {
            return Err(Absage::ZuWeit);
        }
        if self.bestand(i) == 0 {
            return Err(Absage::Leer);
        }
        let leer = Kunde::default();
        let k = self.kunden.get(wer.id).unwrap_or(&leer);
        let wo = match (fach.art.as_str(), fach.bedient) {
            ("schau", _) => Wo::Liefern,
            (_, true) => Wo::Theke,
            _ => Wo::Hand,
        };
        if !k.platz(self.art, wo) {
            return Err(match (wo, k.korb.is_empty()) {
                (Wo::Hand, true) => Absage::HaendeVoll,
                (Wo::Theke, _) => Absage::ThekeVoll,
                _ => Absage::KorbVoll,
            });
        }
        if w.art == "kleidung" && wer.leben.sammlung.contains(&w.id) {
            return Err(Absage::GehoertDir);
        }
        if k.stuecke.iter().filter(|s| s.ware == w.id).count() as i64 >= w.max {
            return Err(Absage::Hoechstens(w.max));
        }
        let mut posten = k.posten();
        match posten.iter_mut().find(|p| p.0 == w.id) {
            Some(p) => p.1 += 1,
            None => posten.push((w.id.clone(), 1)),
        }
        kunde::probe(wer.leben, self.art, &posten, wer.avatar).map_err(Absage::Kauf)?;
        let k = self.da(wer);
        k.kasse = None;
        k.stuecke.iter_mut().for_each(|s| s.gescannt = false);
        k.stuecke.push(Stueck {
            fach: i,
            ware: fach.ware,
            wo,
            gescannt: false,
        });
        Ok(())
    }

    /// Puts the last piece of `id` back on its shelf, from anywhere in the shop.
    pub fn zurueck(&mut self, wer: &Wer, id: &str) -> Result<(), Absage> {
        let k = self.da(wer);
        let i = k.stuecke.iter().rposition(|s| s.ware == id);
        k.stuecke.remove(i.ok_or(Absage::NichtsDabei)?);
        if k.stuecke.is_empty() {
            k.kasse = None;
        }
        Ok(())
    }

    /// Puts everything on till `i`. The staff scans it all, at self-service nothing yet.
    pub fn auflegen(&mut self, wer: &Wer, i: usize) -> Result<(), Absage> {
        let kasse = self.plan.kassen.get(i).ok_or(Absage::GibtEsNicht)?;
        if !wer.nah(kasse.kunde[0], kasse.kunde[1], REICHWEITE) {
            return Err(Absage::NichtAnDerKasse);
        }
        let selbst = kasse.art == "sb";
        if self
            .kunden
            .iter()
            .any(|(id, k)| id != wer.id && k.kasse == Some(i))
        {
            return Err(Absage::KasseBesetzt);
        }
        if self.kunden.get(wer.id).is_none_or(|k| k.stuecke.is_empty()) {
            return Err(Absage::NichtsDabei);
        }
        let k = self.da(wer);
        k.kasse = Some(i);
        k.stuecke.iter_mut().for_each(|s| s.gescannt = !selbst);
        Ok(())
    }

    /// Scans the next piece at a self-service till; returns how many are left.
    pub fn scannen(&mut self, wer: &Wer) -> Result<usize, Absage> {
        let k = self.da(wer);
        if k.kasse.is_none() {
            return Err(Absage::NichtAnDerKasse);
        }
        if let Some(s) = k.stuecke.iter_mut().find(|s| !s.gescannt) {
            s.gescannt = true;
        }
        Ok(k.stuecke.iter().filter(|s| !s.gescannt).count())
    }

    /// Takes everything off the till again.
    pub fn einpacken(&mut self, wer: &Wer) {
        let k = self.da(wer);
        k.kasse = None;
        k.stuecke.iter_mut().for_each(|s| s.gescannt = false);
    }

    /// The bill for everything on the till; the goods stay with the customer until
    /// [`Laden::bezahlt`].
    pub fn bezahlen(&mut self, wer: &Wer) -> Result<Bon, Absage> {
        let k = self.da(wer);
        if k.kasse.is_none() || k.stuecke.is_empty() {
            return Err(Absage::NichtAnDerKasse);
        }
        if k.stuecke.iter().any(|s| !s.gescannt) {
            return Err(Absage::NochNichtGescannt);
        }
        let posten = k.posten();
        kunde::bezahlen(wer.leben, self.art, &posten, &wer.kasse, wer.avatar).map_err(Absage::Kauf)
    }

    /// The money is booked: goods and basket leave the shop's books, the shelf is refilled.
    pub fn bezahlt(&mut self, id: &str, zeit: f64) {
        self.geaendert = true;
        for s in self.kunden.remove(id).into_iter().flat_map(|k| k.stuecke) {
            let v = self.verkauft.entry(s.fach).or_insert((0, 0.0));
            if v.0 == 0 {
                v.1 = zeit + NACHFUELLEN_S;
            }
            v.0 += 1;
        }
    }

    /// Goes into fitting room `i` or out again.
    pub fn kabine(&mut self, wer: &Wer, i: usize) -> Result<(), Absage> {
        let k = *self.plan.kabinen.get(i).ok_or(Absage::GibtEsNicht)?;
        if !wer.nah(k[0], k[1], REICHWEITE) {
            return Err(Absage::ZuWeit);
        }
        if self
            .kunden
            .iter()
            .any(|(id, k)| id != wer.id && k.kabine == Some(i))
        {
            return Err(Absage::KabineBesetzt);
        }
        let k = self.da(wer);
        k.kabine = if k.kabine == Some(i) { None } else { Some(i) };
        Ok(())
    }

    /// Puts clothes on (or off) that the player bought before: free, straight from the rail.
    pub fn anziehen(&mut self, wer: &Wer, i: usize) -> Result<Bon, Absage> {
        let fach = self.plan.faecher.get(i).ok_or(Absage::GibtEsNicht)?;
        if !erreichbar(wer, fach) {
            return Err(Absage::ZuWeit);
        }
        if !wer.leben.sammlung.contains(&fach.ware) {
            return Err(Absage::GibtEsNicht);
        }
        let mut leben = wer.leben.clone();
        let kasse = Kasse {
            stunde: self.art.oeffnet,
            ..wer.kasse
        };
        let id = &fach.ware;
        let kauf = kaufen_bei(&mut leben, &self.art.id, id, 1, &kasse, wer.avatar);
        let kauf = kauf.map_err(Absage::Kauf)?;
        Ok(Bon {
            leben,
            kosten: 0,
            avatar: kauf.avatar,
            lieferung: Vec::new(),
        })
    }
}

/// Whether the customer can take from (or point at) the compartment.
fn erreichbar(wer: &Wer, f: &Fach) -> bool {
    let weit = if f.bedient {
        REICHWEITE_THEKE
    } else {
        REICHWEITE
    };
    wer.nah(f.x, f.z, weit)
}
