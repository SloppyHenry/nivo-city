//! Subway of the preview: tracks in the colour of their line, stations as pale boxes with
//! their stairs. Drawn over everything, though it lies below.

use crate::map::Map;
use crate::metro::doc::{Doc, Stretch};
use crate::metro::line::Line;
use crate::metro::net::STATION_HALF;
use crate::metro::shafts::shafts;
use crate::preview::{Image, Rgb};
use crate::subway;

const UNUSED: Rgb = [150, 150, 160];
const STATION: Rgb = [235, 235, 245];
const EXIT: Rgb = [120, 230, 255];

pub fn draw(map: &Map, img: &mut Image) {
    let Ok(doc) = subway::read(map) else { return };
    let net = doc.net();
    for t in &doc.stretches {
        let line = Line::stored(&net, &t.track, &t.profile);
        let c = color(&doc, t);
        for i in 0..line.pieces.len() {
            for w in line.sections(i, 8.0).windows(2) {
                let p = [&w[0], &w[1]].map(|q| [q.x as f32, q.z as f32]);
                img.line(p[0], p[1], 6.0_f32.max(2.0 * img.mpp), c);
            }
        }
    }
    for h in &doc.halls {
        let s = &h.station;
        let corner = |a: f64, b: f64| {
            let (a, b) = (a * 0.5 * s.len, b * STATION_HALF);
            let x = s.x + a * s.h.cos() - b * s.h.sin();
            [x as f32, (s.z + a * s.h.sin() + b * s.h.cos()) as f32]
        };
        let box_ = [
            corner(-1.0, -1.0),
            corner(1.0, -1.0),
            corner(1.0, 1.0),
            corner(-1.0, 1.0),
        ];
        for i in 0..4 {
            img.line(box_[i], box_[(i + 1) % 4], 1.5 * img.mpp, STATION);
        }
        let used = shafts(h).into_iter().filter(|q| q.used);
        used.for_each(|q| img.dot([q.x as f32, q.z as f32], (2.0 / img.mpp).max(1.0), EXIT));
    }
}

/// Colour of the first line that runs over `t`.
fn color(doc: &Doc, t: &Stretch) -> Rgb {
    let (Some(a), Some(b)) = (t.track.a, t.track.b) else {
        return UNUSED;
    };
    let runs = |w: &[u32]| (w[0], w[1]) == (a.0, b.0) || (w[1], w[0]) == (a.0, b.0);
    let line = doc.services.iter().find(|l| l.stops.windows(2).any(runs));
    let hex = line.and_then(|l| u32::from_str_radix(&l.color, 16).ok());
    hex.map_or(UNUSED, |c| [(c >> 16) as u8, (c >> 8) as u8, c as u8])
}
