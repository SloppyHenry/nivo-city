//! Who stands in which bay. The one place that knows: tickets, displays, city cars and tow
//! service all ask here.

use std::collections::BTreeMap;

use super::Refusal;
use super::site::{Bay, Site, Size};

/// Bays that count for the "free" display of a kind; None = all.
#[derive(Clone, Copy, Debug, Default)]
pub struct Wish<'a> {
    pub level: Option<i64>,
    pub kind: Option<&'a str>,
    pub size: Option<Size>,
}

impl Wish<'_> {
    fn takes(&self, b: &Bay) -> bool {
        self.level.is_none_or(|l| l == b.level)
            && self.kind.is_none_or(|k| k == b.kind)
            && self.size.is_none_or(|s| b.fits(&s))
    }
}

/// Occupants by site and bay. An occupant is a text such as `own:<player>`, `lent:<player>`,
/// `city:<number>` or `unit:<vehicle>` and stands in one bay at most.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Occupancy {
    taken: BTreeMap<(String, String), String>,
}

impl Occupancy {
    /// Entries as saved, unchecked: `Parking::set_sites` sorts out what no longer exists.
    pub fn stored(entries: impl Iterator<Item = (String, String, String)>) -> Occupancy {
        Occupancy {
            taken: entries.map(|(s, b, w)| ((s, b), w)).collect(),
        }
    }

    /// `who` stands in bay `id` from now on and leaves the one before.
    pub fn occupy(&mut self, site: &Site, id: &str, who: &str) -> Result<(), Refusal> {
        let bay = site.bay(id).ok_or(Refusal::UnknownBay)?;
        if !bay.reserved.is_empty() && !who.starts_with(&bay.reserved) {
            return Err(Refusal::BayReserved);
        }
        match self.who(&site.key, id) {
            Some(other) if other != who => return Err(Refusal::BayTaken),
            Some(_) => return Ok(()),
            None => {}
        }
        self.release(who);
        let key = (site.key.clone(), id.to_string());
        self.taken.insert(key, who.to_string());
        Ok(())
    }

    /// `who` left; true if it stood anywhere.
    pub fn release(&mut self, who: &str) -> bool {
        let before = self.taken.len();
        self.taken.retain(|_, w| w != who);
        self.taken.len() != before
    }

    pub fn who(&self, site: &str, id: &str) -> Option<&str> {
        let key = (site.to_string(), id.to_string());
        self.taken.get(&key).map(String::as_str)
    }

    /// Site and bay of `who`.
    pub fn bay_of(&self, who: &str) -> Option<(&str, &str)> {
        (self.taken.iter())
            .find(|(_, w)| *w == who)
            .map(|((s, b), _)| (s.as_str(), b.as_str()))
    }

    /// Free bays for everyone that fit `wish`; reserved ones never count.
    pub fn free<'a>(&'a self, site: &'a Site, wish: Wish<'a>) -> impl Iterator<Item = &'a Bay> {
        site.bays.iter().filter(move |b| {
            b.reserved.is_empty() && wish.takes(b) && self.who(&site.key, &b.id).is_none()
        })
    }

    /// The free bay nearest to `p`, plain ones before those for a special use.
    pub fn nearest_free<'a>(
        &'a self,
        site: &'a Site,
        wish: Wish<'a>,
        p: [f64; 2],
    ) -> Option<&'a Bay> {
        let rank = |b: &Bay| (b.kind != "pkw", (b.at[0] - p[0]).hypot(b.at[1] - p[1]));
        self.free(site, wish).min_by(|a, b| {
            let (a, b) = (rank(a), rank(b));
            a.0.cmp(&b.0).then(a.1.total_cmp(&b.1))
        })
    }

    pub fn entries(&self) -> impl Iterator<Item = (&str, &str, &str)> {
        (self.taken.iter()).map(|((s, b), w)| (s.as_str(), b.as_str(), w.as_str()))
    }
}
