//! The state of all parking sites and what players may do with it.

use std::collections::BTreeMap;

use serde_json::{Map, Value, json};

use super::Refusal;
use super::barrier::Barrier;
use super::occupancy::{Occupancy, Wish};
use super::site::Site;
use super::ticket::{Funds, Payment, Ticket};

/// A site moved in the editor keeps its cars and tickets up to this far (m).
const MOVED: f64 = 30.0;
/// Against broken or hostile data.
pub(super) const MAX_TICKETS: usize = 2_000;
pub(super) const MAX_DEBTORS: usize = 5_000;
pub(super) const MAX_DEBT: i64 = 100_000;

/// Cars that outlive a restart; borrowed and city cars do not.
pub const OWN: &str = "own:";

/// A car where it was last seen.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct Seen {
    pub at: [f64; 2],
    pub y: Option<f64>,
    pub half: f64,
}

/// Where something is: xz and, if known, the height.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Spot {
    pub at: [f64; 2],
    pub y: Option<f64>,
}

/// A driver with the car and the money at hand.
#[derive(Clone, Copy, Debug)]
pub struct Driver<'a> {
    pub id: &'a str,
    pub car: &'a str,
    pub funds: Funds,
}

/// What happened, for the caller to book and to tell.
#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    In {
        car: String,
        site: String,
        pay: Payment,
    },
    Out {
        car: String,
        site: String,
        pay: Payment,
    },
    /// The car stood in the lane without a driver and goes to this bay.
    Move {
        car: String,
        site: String,
        bay: String,
        at: [f64; 2],
        yaw: f64,
    },
}

impl Event {
    pub fn json(&self) -> Value {
        match self {
            Event::In { car, site, pay } => json!({
                "art": "ein", "auto": car, "anlage": site, "zahlung": pay }),
            Event::Out { car, site, pay } => json!({
                "art": "aus", "auto": car, "anlage": site, "zahlung": pay }),
            Event::Move {
                car,
                site,
                bay,
                at,
                yaw,
            } => json!({
                "art": "umsetzen", "auto": car, "anlage": site, "platz": bay,
                "x": at[0], "z": at[1], "yaw": yaw }),
        }
    }
}

#[derive(Debug, Default)]
pub struct Parking {
    pub(super) sites: Vec<Site>,
    /// One per gate of `sites`.
    pub(super) barriers: Vec<Vec<Barrier>>,
    pub occupancy: Occupancy,
    pub(super) tickets: Vec<Ticket>,
    pub(super) debts: BTreeMap<String, i64>,
    /// Cars standing in a lane without a driver: site and since when.
    pub(super) in_the_way: BTreeMap<String, (String, f64)>,
    pub(super) cars: BTreeMap<String, Seen>,
    /// The public view changed since [`Parking::take_changed`].
    pub(super) changed: bool,
}

/// Half a car's length (m), within reason.
pub(super) fn half_of(length: f64) -> f64 {
    if length.is_finite() {
        length.clamp(1.0, 30.0) / 2.0
    } else {
        2.5
    }
}

pub(super) fn between(v: f64, range: (f64, f64)) -> bool {
    v >= range.0 && v <= range.1
}

impl Parking {
    pub fn sites(&self) -> &[Site] {
        &self.sites
    }

    pub fn site(&self, key: &str) -> Option<&Site> {
        self.sites.iter().find(|s| s.key == key)
    }

    pub(super) fn index(&self, key: &str) -> Result<usize, Refusal> {
        (self.sites.iter().position(|s| s.key == key)).ok_or(Refusal::UnknownSite)
    }

    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }

    /// The sites of the map. Cars and tickets stay with a site that moved a little; those of a
    /// removed one are let go, free of charge.
    pub fn set_sites(&mut self, sites: Vec<Site>) {
        let old = std::mem::replace(&mut self.sites, sites);
        let mut kept = std::mem::take(&mut self.barriers);
        self.barriers = (self.sites.iter())
            .map(|s| match old.iter().position(|o| o == s) {
                Some(i) => std::mem::take(&mut kept[i]),
                None => vec![Barrier::default(); s.gates.len()],
            })
            .collect();
        let before = std::mem::take(&mut self.occupancy);
        for (site, bay, who) in before.entries() {
            if let Some(s) = successor(&self.sites, site) {
                // A bay that no longer exists is simply left.
                let _ = self.occupancy.occupy(s, bay, who);
            }
        }
        let sites = &self.sites;
        self.tickets.retain_mut(|t| {
            let to = successor(sites, &t.site).map(|s| s.key.clone());
            let stays = to.is_some();
            t.site = to.unwrap_or_default();
            stays
        });
        self.in_the_way.clear();
        self.changed = true;
    }

    /// For everyone: free bays per site and level, and which barriers are up.
    pub fn view(&self) -> Value {
        let sites = self.sites.iter().zip(&self.barriers).map(|(s, b)| {
            let mut levels = Map::new();
            for bay in &s.bays {
                levels.entry(bay.level.to_string()).or_insert(json!(0));
            }
            for bay in self.occupancy.free(s, Wish::default()) {
                let n = levels[&bay.level.to_string()].as_i64().unwrap_or(0);
                levels[&bay.level.to_string()] = json!(n + 1);
            }
            json!({
                "id": s.key,
                "frei": self.free_for(s, None, ""),
                "gesamt": s.bays.iter().filter(|b| b.reserved.is_empty()).count(),
                "ebenen": levels,
                "schranken": b.iter().map(|b| i64::from(b.wants_open())).collect::<Vec<_>>(),
            })
        });
        Value::Array(sites.collect())
    }

    /// What outlives a restart.
    pub fn save(&self) -> Value {
        let tickets: Vec<&Ticket> = (self.tickets.iter())
            .filter(|t| t.inside && t.car.starts_with(OWN))
            .collect();
        let bays: Vec<_> = (self.occupancy.entries())
            .filter(|(_, _, who)| who.starts_with(OWN))
            .collect();
        json!({ "scheine": tickets, "offen": self.debts, "plaetze": bays })
    }

    /// Takes over a saved state; unusable parts are left out. The bays wait for
    /// [`Parking::set_sites`].
    pub fn load(&mut self, v: &Value) {
        let list = |k: &str| {
            v.get(k)
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default()
        };
        self.tickets.clear();
        for raw in list("scheine").into_iter().take(MAX_TICKETS) {
            if let Ok(t) = serde_json::from_value::<Ticket>(raw)
                && t.since.is_finite()
                && t.paid_until.is_finite()
                && t.paid >= 0
                && self.ticket(&t.car).is_none()
            {
                self.tickets.push(t);
            }
        }
        let debts = v
            .get("offen")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        self.debts = (debts.iter().take(MAX_DEBTORS))
            .filter_map(|(who, n)| Some((who.clone(), n.as_f64()? as i64)))
            .filter(|(_, n)| *n > 0)
            .map(|(who, n)| (who, n.min(MAX_DEBT)))
            .collect();
        let bays = list("plaetze").into_iter().filter_map(|raw| {
            let (site, bay, who): (String, String, String) = serde_json::from_value(raw).ok()?;
            Some((site, bay, who))
        });
        self.occupancy = Occupancy::stored(bays.take(MAX_TICKETS));
        self.cars.clear();
        self.in_the_way.clear();
        self.changed = true;
        if !self.sites.is_empty() {
            let sites = self.sites.clone();
            self.set_sites(sites);
        }
    }
}

/// The site `key` names now: itself, or the nearest of the same model close by.
fn successor<'a>(sites: &'a [Site], key: &str) -> Option<&'a Site> {
    if let Some(s) = sites.iter().find(|s| s.key == key) {
        return Some(s);
    }
    let (model, place) = key.rsplit_once('@')?;
    let (x, z) = place.split_once(',')?;
    let at: [f64; 2] = [x.parse().ok()?, z.parse().ok()?];
    let far = |s: &Site| (s.at[0] - at[0]).hypot(s.at[1] - at[1]);
    (sites.iter())
        .filter(|s| s.model == model && far(s) <= MOVED)
        .min_by(|a, b| far(a).total_cmp(&far(b)))
}
