//! The shop over time: customers walking out, shelves being refilled, what clients may see.

use serde_json::{Value, json};

use super::kunde::Wo;
use super::laden::{Laden, NACHFUELLEN_S, REICHWEITE};

/// Goods of a customer who does nothing go back after this time (s).
pub const LIEGENGELASSEN_S: f64 = 900.0;
/// The alarm gates stand this far outside the sales area (m).
const SCHRANKE: f64 = 0.7;

impl Laden {
    /// The customer stands at (x, z). True if that set off the alarm.
    pub fn bewegt(&mut self, id: &str, x: f64, z: f64) -> bool {
        let Some(k) = self.kunden.get_mut(id) else {
            return false;
        };
        if !self.plan.drin(x, z, SCHRANKE) {
            return self.gegangen(id);
        }
        let weg = |p: &[f64; 3], weit: f64| (p[0] - x).hypot(p[1] - z) > weit;
        if let Some(i) = k.kasse
            && weg(&self.plan.kassen[i].kunde, REICHWEITE)
        {
            k.kasse = None;
            k.stuecke.iter_mut().for_each(|s| s.gescannt = false);
            self.geaendert = true;
        }
        if let Some(i) = k.kabine
            && weg(&self.plan.kabinen[i], REICHWEITE)
        {
            k.kabine = None;
            self.geaendert = true;
        }
        false
    }

    /// The customer is gone: basket and goods go back. True if there were unpaid goods.
    pub fn gegangen(&mut self, id: &str) -> bool {
        let k = self.kunden.remove(id);
        self.geaendert |= k.is_some();
        // The delivery list is only paper, nothing was carried out.
        k.is_some_and(|k| k.stuecke.iter().any(|s| s.wo != Wo::Liefern))
    }

    /// Refills shelves and clears the baskets of customers who stopped doing anything.
    pub fn tick(&mut self, zeit: f64) {
        for v in self.verkauft.values_mut().filter(|v| v.0 > 0) {
            while v.0 > 0 && zeit >= v.1 {
                v.0 -= 1;
                v.1 += NACHFUELLEN_S;
                self.geaendert = true;
            }
        }
        self.verkauft.retain(|_, v| v.0 > 0);
        let alt = self.kunden.len();
        self.kunden
            .retain(|_, k| zeit - k.zuletzt < LIEGENGELASSEN_S);
        self.geaendert |= alt != self.kunden.len();
    }

    pub fn kunden_ids(&self) -> impl Iterator<Item = &String> {
        self.kunden.keys()
    }

    /// Nobody inside and all shelves full: the shop can be forgotten.
    pub fn ruht(&self) -> bool {
        self.kunden.is_empty() && self.verkauft.is_empty()
    }

    /// Whether something changed since the last call.
    pub fn nimm_geaendert(&mut self) -> bool {
        std::mem::take(&mut self.geaendert)
    }

    /// What every client near the shop may see: missing pieces per compartment and the
    /// customers with their goods.
    pub fn ansicht(&self) -> Value {
        let fehlt: Vec<[usize; 2]> = (0..self.plan.faecher.len())
            .map(|i| [i, self.plan.faecher[i].platz - self.bestand(i)])
            .filter(|f| f[1] > 0)
            .collect();
        let kunden: serde_json::Map<String, Value> = self
            .kunden
            .iter()
            .map(|(id, k)| {
                let stuecke: Vec<Value> = k
                    .stuecke
                    .iter()
                    .map(|s| json!([s.fach, s.gescannt]))
                    .collect();
                let nr = |o: Option<usize>| o.map_or(-1, |i| i as i64);
                let v = json!({"korb": k.korb, "stuecke": stuecke, "kasse": nr(k.kasse),
                    "kabine": nr(k.kabine)});
                (id.clone(), v)
            })
            .collect();
        json!({"fehlt": fehlt, "kunden": kunden})
    }
}
