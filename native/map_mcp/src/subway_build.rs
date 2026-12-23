//! Building steps on the subway: every step works on a copy, is checked with the game's rules
//! and is refused with the reason if it brings a new error.

use crate::map::Map;
use crate::metro::build::Via;
use crate::metro::check::{self, Finding};
use crate::metro::doc::Doc;
use crate::metro::edit::Edit;
use crate::metro::hall::{Wish, apart};
use crate::metro::net::{Net, Station};
use crate::metro::rooms::is_free;
use crate::metro::site::Site;
use crate::metro::snap::Way;
use crate::metro::words::words;
use crate::subway::{self, key};
use crate::subway_words::{self, finding, reasons};
use serde_json::{Value, json};

/// Snapping to streets and tracks in m.
const SNAP: f64 = 12.0;
/// How far a better place is looked for in m.
const REACH: f64 = 400.0;
const MODULE: f64 = 16.0;
const NO_EXIT: &str = "no free station end: every station has two ends with one track each; see \
    metro_info, remove a track or put another station between";

/// The subway being changed with everything around it.
pub struct Work {
    pub doc: Doc,
    pub site: Site,
    before: Vec<(u8, u32, i64)>,
}

/// What a new or changed station shall be like; None = as it is or automatic.
#[derive(Default)]
pub struct Look {
    pub name: Option<String>,
    pub wall: Option<String>,
    pub exits: Option<Vec<String>>,
}

pub struct Spot {
    pub at: [f64; 2],
    pub heading: f64,
    pub modules: f64,
    pub snap: bool,
    pub link: bool,
}

impl Work {
    pub fn new(map: &Map) -> Result<Work, String> {
        let (doc, site) = (subway::read(map)?, subway::site(map));
        let before = check::check(&doc, &site).iter().map(key).collect();
        Ok(Work { doc, site, before })
    }

    /// Stores the new state if it brings no new error; hints go into the answer.
    pub fn finish(self, map: &mut Map, what: &str, mut out: Value) -> Result<Value, String> {
        let found = self.fresh();
        let bad: Vec<&Finding> = found.iter().filter(|f| words(&self.doc, f).error).collect();
        if !bad.is_empty() {
            return Err(format!("{what}: {}", reasons(&self.doc, &bad)));
        }
        if !found.is_empty() {
            let hints = found.iter().map(|f| finding(&self.doc, f));
            out["hints"] = json!(hints.collect::<Vec<_>>());
        }
        subway::store(map, &self.doc);
        Ok(out)
    }

    /// Findings that were not there before.
    fn fresh(&self) -> Vec<Finding> {
        let mut all = check::check(&self.doc, &self.site);
        all.retain(|f| !self.before.contains(&key(f)));
        all
    }

    fn station(&self, id: u32) -> Value {
        let hall = self.doc.halls.iter().find(|h| h.station.id == id);
        hall.map_or(Value::Null, |h| {
            subway_words::station(&self.doc, h, Some(&self.site))
        })
    }

    pub fn known(&self, id: u32) -> Result<(), String> {
        let halls = &self.doc.halls;
        if halls.iter().any(|h| h.station.id == id) {
            return Ok(());
        }
        Err(format!("no station {id}; metro_info lists them"))
    }

    fn dress(&mut self, id: u32, look: Look) {
        let Some(h) = self.doc.halls.iter_mut().find(|h| h.station.id == id) else {
            return;
        };
        if let Some(n) = look.name {
            h.name = n.chars().take(100).collect();
        }
        if let Some(w) = look.wall {
            h.wall = w;
        }
        if let Some(e) = look.exits {
            h.exits = e;
        }
    }

    /// Where else a station like `id` would fit, as a sentence.
    fn elsewhere(&self, before: &Net, id: u32) -> String {
        let hall = self.doc.halls.iter().find(|h| h.station.id == id);
        let spot = hall.and_then(|h| {
            let s = self.site.next_spot(before, h, REACH)?;
            let d = (s.x - h.station.x).hypot(s.z - h.station.z);
            (d > 1.0).then(|| format!(" | It fits at x {:.0}, z {:.0} ({d:.0} m away).", s.x, s.z))
        });
        spot.unwrap_or_else(|| {
            format!(" | No street within {REACH:.0} m has room for it; wide streets (MAIN) do.")
        })
    }
}

pub fn station_add(map: &mut Map, spot: &Spot, look: Look) -> Result<Value, String> {
    let mut w = Work::new(map)?;
    let old = w.doc.net();
    let mut e = Edit {
        net: old.clone(),
        site: w.site,
        // Without a pointer nothing may stop half way to the street.
        way: Way::Click,
        ..Edit::default()
    };
    e.rest();
    let wish = Wish {
        len: spot.modules * MODULE,
        h: spot.heading,
        link: spot.link,
        free: !spot.snap,
    };
    e.hall_to(spot.at, SNAP, &wish);
    if e.blocked {
        return Err(
            "a track runs here, but its curve is too tight for a station on it; \
            choose a straighter part of the track"
                .into(),
        );
    }
    e.hall_click();
    let new = |s: &&Station| old.station(s.id).is_none();
    let s = e.net.stations.iter().find(new).cloned();
    let s = s.ok_or("no room for a station here: another station or a track is too close")?;
    w.site = e.site;
    w.doc = w.doc.merged(&e.net, &w.site);
    w.dress(s.id, look);
    let mut out = json!({"station": w.station(s.id)});
    let moved = (s.x - spot.at[0]).hypot(s.z - spot.at[1]);
    if moved > 1.0 {
        out["moved_m"] = json!((moved * 10.0).round() / 10.0);
    }
    let hint = w.elsewhere(&old, s.id);
    let what = "station not placed";
    w.finish(map, what, out).map_err(|e| e + &hint)
}

/// New place or shape of a station; None = as it is.
#[derive(Default)]
pub struct Change {
    pub to: Option<[f64; 2]>,
    pub heading: Option<f64>,
    pub modules: Option<f64>,
}

pub fn station_change(
    map: &mut Map,
    id: u32,
    c: &Change,
    look: Look,
    auto: bool,
) -> Result<Value, String> {
    let mut w = Work::new(map)?;
    w.known(id)?;
    let old = w.doc.net();
    let mut net = old.clone();
    let mut s = net.station(id).cloned().ok_or("no such station")?;
    let place = c.to.is_some() || c.heading.is_some() || c.modules.is_some();
    if place {
        [s.x, s.z] = c.to.unwrap_or([s.x, s.z]);
        s.h = c.heading.unwrap_or(s.h);
        s.len = c.modules.map_or(s.len, |m| m * MODULE);
        s.y = w.site.rail(&s);
        net.set_station(s.clone());
        if apart(&net, &s, None) > 0.0 {
            return Err(
                "station not changed: another station or a track is too close there".into(),
            );
        }
        w.doc = w.doc.merged(&net, &w.site);
    }
    w.dress(id, look);
    if auto && let Some(h) = w.doc.halls.iter_mut().find(|h| h.station.id == id) {
        h.exits = w.site.exits(h);
    }
    let out = json!({"station": w.station(id)});
    let hint = if place {
        w.elsewhere(&old, id)
    } else {
        String::new()
    };
    w.finish(map, "station not changed", out)
        .map_err(|e| e + &hint)
}

/// Track between two stations through `via` ([x, z] and depth below the surface).
pub fn track_add(
    map: &mut Map,
    ends: [u32; 2],
    via: &[([f64; 2], Option<f64>)],
    replace: bool,
) -> Result<Value, String> {
    let mut w = Work::new(map)?;
    let [a, b] = ends;
    w.known(a)?;
    w.known(b)?;
    if a == b {
        return Err("from and to are the same station".into());
    }
    let mut net = w.doc.net();
    let same = |t: &crate::metro::net::Track| {
        let e = [t.a, t.b].map(|s| s.map(|s| s.0));
        e == [Some(a), Some(b)] || e == [Some(b), Some(a)]
    };
    if net.tracks.iter().any(same) {
        if !replace {
            return Err(
                "these stations are connected already; replace=true builds the track anew".into(),
            );
        }
        net.tracks.retain(|t| !same(t));
    }
    let via: Vec<Via> = via
        .iter()
        .map(|(p, deep)| Via {
            p: *p,
            y: deep.map(|d| w.site.surface(p[0], p[1]) - d),
        })
        .collect();
    let bare = w.doc.merged(&net, &w.site);
    let free = |t: &crate::metro::net::Track| is_free(&bare, &net, t, &w.site);
    let choice = net.connect(a, b, &via, &w.site, &free).ok_or(NO_EXIT)?;
    let mut t = choice.track;
    t.id = net.new_id();
    let id = t.id;
    net.tracks.push(t);
    w.doc = w.doc.merged(&net, &w.site);
    let track = w.doc.stretches.iter().find(|t| t.track.id == id);
    let mut out = json!({"track": track.map(|t| subway_words::track(&w.doc, t)),
        "lines": w.doc.services.iter().map(subway_words::line).collect::<Vec<_>>()});
    if via.is_empty() && track.is_some_and(|t| !t.track.points.is_empty()) {
        out["note"] = json!("the direct way was not possible, the track goes around");
    }
    w.finish(map, "track not built", out)
}
