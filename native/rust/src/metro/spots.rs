//! Finds the nearest place where a station fits, for the advice beside a refusal.

use super::check::place;
use super::doc::Hall;
use super::hall::apart;
use super::net::{Net, Station};
use super::site::Site;

/// Distance between two tried places along a street in m.
const STEP: f64 = 4.0;

impl Site {
    /// Nearest place within `reach` m on a street where a station like `hall` fits with stairs
    /// to both platforms.
    pub fn next_spot(&self, net: &Net, hall: &Hall, reach: f64) -> Option<Station> {
        let p = [hall.station.x, hall.station.z];
        let mut all: Vec<(f64, [f64; 2], f64)> = Vec::new();
        for s in &self.axes {
            let (dx, dz) = (s.b[0] - s.a[0], s.b[1] - s.a[1]);
            let n = (dx.hypot(dz) / STEP).ceil().max(1.0) as usize;
            for i in 0..=n {
                let t = i as f64 / n as f64;
                let q = [s.a[0] + dx * t, s.a[1] + dz * t];
                let d = (q[0] - p[0]).hypot(q[1] - p[1]);
                if d < reach {
                    all.push((d, q, dz.atan2(dx)));
                }
            }
        }
        all.sort_by(|a, b| a.0.total_cmp(&b.0));
        all.iter().find_map(|(_, q, h)| {
            let mut s = Station {
                x: q[0],
                z: q[1],
                h: *h,
                ..hall.station.clone()
            };
            s.y = self.rail(&s);
            self.fits(net, hall, &s).then_some(s)
        })
    }

    fn fits(&self, net: &Net, hall: &Hall, s: &Station) -> bool {
        let mut h = Hall {
            station: s.clone(),
            ..hall.clone()
        };
        h.exits = self.exits(&h);
        let mut found = Vec::new();
        place(&h, self, &mut found);
        found.is_empty() && apart(net, s, None) <= 0.0
    }
}
