//! Depth, deleting and smoothing of what is already built.

use super::edit::Edit;
use super::line::{FLAT, Line, bad_track};
use super::net::{Net, Track};
use super::shift::{What, insert, touches};
use super::site::Site;

/// Deepest rail top below the surface in m.
const DEEPEST: f64 = 40.0;

impl Edit {
    /// Changes the depth by `by` m, as far as the grade allows. Returns the new rail top.
    pub fn sink(&mut self, what: What, by: f64) -> Option<f64> {
        let mut net = self.net.clone();
        let mut what = what;
        if let What::Track(id, piece, s) = what {
            what = What::Point(id, insert(&mut net, id, piece, s)?);
        }
        let old = depth(&net, what)?;
        let top = highest(&net, what, &self.site);
        let want = (old + by).clamp(top - DEEPEST, top);
        let fits = |y: f64| {
            let mut n = net.clone();
            set_depth(&mut n, what, y);
            let ok = |t: &Track| !concerns(t, what) || bad_track(&n, t, &self.site) <= 0.0;
            n.tracks.iter().all(ok).then_some(n)
        };
        let (mut y, mut best) = (want, fits(want));
        let led = best.is_none();
        if best.is_none() {
            let (mut lo, mut hi) = (0.0, 1.0);
            for _ in 0..12 {
                let mid = 0.5 * (lo + hi);
                match fits(old + (want - old) * mid) {
                    Some(n) => {
                        (y, best) = (old + (want - old) * mid, Some(n));
                        lo = mid;
                    }
                    None => hi = mid,
                }
            }
        }
        let net = best?;
        if self.deep == Some(what) {
            self.net = net;
            self.redo.clear();
        } else {
            self.commit(net);
            self.deep = Some(what);
        }
        self.shown = self.net.clone();
        self.guide.led = led;
        Some(y)
    }

    pub fn delete(&mut self, what: What) {
        let mut net = self.net.clone();
        match what {
            What::Station(id) => net.remove_station(id, &self.site),
            What::Track(id, ..) => net.tracks.retain(|t| t.id != id),
            What::Point(id, i) => {
                let Some(at) = net.tracks.iter().position(|t| t.id == id) else {
                    return;
                };
                let mut t = net.tracks.remove(at);
                t.points.remove(i);
                if i > 0 {
                    net.relax(&mut t, i - 1);
                }
                if i < t.points.len() {
                    net.relax(&mut t, i);
                }
                if t.nodes_count() >= 2 {
                    net.tracks.insert(at, t);
                }
            }
        }
        self.commit(net);
    }

    /// Lets a whole track settle; stays unchanged if that would break a rule.
    pub fn smooth(&mut self, id: u32) -> bool {
        let mut net = self.net.clone();
        let Some(at) = net.tracks.iter().position(|t| t.id == id) else {
            return false;
        };
        let mut t = net.tracks.remove(at);
        for p in &mut t.points {
            p.fix = false;
        }
        net.smooth(&mut t);
        if bad_track(&net, &t, &self.site) > 0.0 {
            return false;
        }
        net.tracks.insert(at, t);
        self.commit(net);
        true
    }
}

fn depth(net: &Net, what: What) -> Option<f64> {
    match what {
        What::Station(id) => net.station(id).map(|s| s.y),
        What::Point(id, i) => {
            let t = net.tracks.iter().find(|t| t.id == id)?;
            let line = Line::new(net, t, None);
            let s = line.at.get(i + usize::from(t.a.is_some()))?;
            Some(line.profile.at(*s))
        }
        What::Track(..) => None,
    }
}

/// Highest rail top at the place of `what`: right below the surface.
fn highest(net: &Net, what: What, site: &Site) -> f64 {
    match what {
        What::Station(id) => net.station(id).map_or(FLAT, |s| site.rail(s)),
        What::Point(id, i) => {
            let t = net.tracks.iter().find(|t| t.id == id);
            let p = t.and_then(|t| t.points.get(i));
            p.map_or(FLAT, |p| site.surface(p.node.x, p.node.z) + FLAT)
        }
        What::Track(..) => FLAT,
    }
}

fn set_depth(net: &mut Net, what: What, y: f64) {
    match what {
        What::Station(id) => {
            if let Some(s) = net.stations.iter_mut().find(|s| s.id == id) {
                s.y = y;
            }
        }
        What::Point(id, i) => {
            if let Some(p) = net.track_mut(id).and_then(|t| t.points.get_mut(i)) {
                p.y = Some(y);
            }
        }
        What::Track(..) => {}
    }
}

fn concerns(t: &Track, what: What) -> bool {
    match what {
        What::Station(id) => touches(t, id),
        What::Point(id, _) | What::Track(id, ..) => t.id == id,
    }
}
