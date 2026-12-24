//! Turning cars that come at each other at a junction with lights: both have green, in the
//! middle each has the other one right ahead, and nose to nose neither can go on. Only one of the two paths
//! is given at a time, by the same [`super::gate::Gate`] as at junctions without lights.

use std::collections::HashMap;

use super::driver::LEAD_WIDTH;
use super::lanes::{Kind, LaneNet, Piece};
use super::swerve::local;

/// Two cars this far apart (m, centres) that have each other ahead both stop for good.
const MEET: f32 = 10.0;
/// Start directions this much against each other count as oncoming (cosine).
const ONCOMING: f32 = -0.7;
/// End direction this far off the start (cosine) is a turn.
const TURN: f32 = 0.7;
/// Junctions further apart than this (m) have nothing to do with each other.
const REACH: f32 = 60.0;
/// Distance between two looks along a path (m).
const STEP: f64 = 0.5;

/// A turn path from an approach with a light.
struct Turn {
    link: i32,
    from: [f32; 2],
    /// Places and directions along the path.
    way: Vec<([f32; 2], [f32; 2])>,
}

/// Turn path -> oncoming turn paths it cannot be driven together with.
pub fn oncoming(net: &LaneNet) -> HashMap<i32, Vec<i32>> {
    let turns: Vec<Turn> = (0..net.pieces.len())
        .filter(|&i| lit_turn(net, &net.pieces[i]))
        .map(|i| Turn::new(net, i))
        .collect();
    let mut out: HashMap<i32, Vec<i32>> = HashMap::new();
    for a in &turns {
        for b in turns.iter().filter(|b| b.link != a.link && a.meets(b)) {
            out.entry(a.link).or_default().push(b.link);
        }
    }
    out
}

fn lit_turn(net: &LaneNet, p: &Piece) -> bool {
    p.kind == Kind::Link && p.src >= 0 && net.pieces[p.src as usize].light >= 0 && turns(p)
}

fn turns(p: &Piece) -> bool {
    let n = p.points.len();
    if n < 3 {
        return false;
    }
    let (a, b) = (
        towards(p.points[0], p.points[1]),
        towards(p.points[n - 2], p.points[n - 1]),
    );
    a[0] * b[0] + a[1] * b[1] < TURN
}

fn towards(a: [f32; 3], b: [f32; 3]) -> [f32; 2] {
    let (x, z) = (b[0] - a[0], b[2] - a[2]);
    let l = x.hypot(z).max(1e-6);
    [x / l, z / l]
}

fn apart(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

impl Turn {
    fn new(net: &LaneNet, i: usize) -> Self {
        let p = &net.pieces[i];
        let steps = (p.length as f64 / STEP).ceil() as usize;
        let at = |k: usize| {
            let s = (k as f64 * STEP).min(p.length as f64);
            let q = net.point_at(i, s);
            ([q[0], q[2]], net.heading_at(i, s))
        };
        Turn {
            link: i as i32,
            from: towards(p.points[0], p.points[1]),
            way: (0..=steps).map(at).collect(),
        }
    }

    fn meets(&self, o: &Turn) -> bool {
        self.from[0] * o.from[0] + self.from[1] * o.from[1] < ONCOMING
            && apart(self.way[0].0, o.way[0].0) < REACH
            && (self.way.iter()).any(|&p| o.way.iter().any(|&q| face(p, q)))
    }
}

/// Whether cars at `a` and `b` (place, direction) each have the other one right ahead.
fn face(a: ([f32; 2], [f32; 2]), b: ([f32; 2], [f32; 2])) -> bool {
    let sees = |p: ([f32; 2], [f32; 2]), q: [f32; 2]| {
        let (ahead, side) = local(p.0, p.1, q);
        ahead > 0.0 && side.abs() <= LEAD_WIDTH as f32
    };
    apart(a.0, b.0) < MEET && sees(a, b.0) && sees(b, a.0)
}

#[cfg(test)]
#[path = "turns_tests.rs"]
mod tests;
