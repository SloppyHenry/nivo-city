//! What the display needs: every track piece with a key made from its shape. A piece that
//! did not change keeps its key and its mesh, so only the touched pieces are built again.

use super::edit::Edit;
use super::line::{Line, STEP, Section};
use super::net::{Net, STATION_HALF};
use std::hash::{DefaultHasher, Hash, Hasher};

/// Height between the rail tops of two tunnels that cross in m.
const CLEAR: f64 = 7.0;

pub struct Strip {
    pub key: i64,
    pub track: u32,
    pub sections: Vec<Section>,
}

#[derive(Default)]
pub struct View {
    pub strips: Vec<Strip>,
    /// Per point: track, index, x, z, height, 1 if its height was set by hand.
    pub points: Vec<[f64; 6]>,
    /// Track being worked on, 0 = none.
    pub track: u32,
    pub length: f64,
    /// Smallest radius and steepest grade of the track being worked on.
    pub radius: f64,
    pub grade: f64,
    /// The track being worked on hits another one at the same height.
    pub clash: bool,
}

fn key(track: u32, at: &[Section]) -> i64 {
    let mut h = DefaultHasher::new();
    track.hash(&mut h);
    for s in at {
        for v in [s.x, s.z, s.y] {
            ((v * 1e4).round() as i64).hash(&mut h);
        }
    }
    h.finish() as i64
}

impl View {
    pub fn new(edit: &Edit) -> Self {
        let mut out = Self {
            radius: f64::INFINITY,
            ..Self::default()
        };
        for t in &edit.shown.tracks {
            let line = Line::new(&edit.shown, t, Some(&edit.site));
            for i in 0..line.pieces.len() {
                let sections = line.sections(i, STEP);
                out.strips.push(Strip {
                    key: key(t.id, &sections),
                    track: t.id,
                    sections,
                });
            }
            let shift = usize::from(t.a.is_some());
            for (i, p) in t.points.iter().enumerate() {
                let y = line.at.get(i + shift).map_or(0.0, |s| line.profile.at(*s));
                let own = f64::from(u8::from(p.y.is_some()));
                out.points
                    .push([f64::from(t.id), i as f64, p.node.x, p.node.z, y, own]);
            }
            if changed(&edit.net, t) {
                out.track = t.id;
                out.length = line.length();
                out.radius = line.radius();
                out.grade = line.profile.steepest();
            }
        }
        out.clash = out.track != 0 && out.hits_another();
        out
    }

    fn hits_another(&self) -> bool {
        let own = self.strips.iter().filter(|s| s.track == self.track);
        let other: Vec<&Section> = self
            .strips
            .iter()
            .filter(|s| s.track != self.track)
            .flat_map(|s| s.sections.iter().step_by(4))
            .collect();
        own.flat_map(|s| s.sections.iter().step_by(3)).any(|a| {
            other.iter().any(|b| {
                (a.y - b.y).abs() < CLEAR && (a.x - b.x).hypot(a.z - b.z) < 2.0 * STATION_HALF * 0.6
            })
        })
    }
}

fn changed(saved: &Net, t: &super::net::Track) -> bool {
    saved.tracks.iter().find(|o| o.id == t.id) != Some(t)
}
