//! Alignments built directly by the curve tool: a tangent arc that continues a street end,
//! and a corner rounded with an arc between two transition curves (the corner point is
//! where both straights meet).

use super::element::{Element, Pose, end};
use super::fit::wrap;
use std::f64::consts::PI;

/// Largest turn of a single arc or corner (rad); beyond it the shape folds back.
const MAX_TURN: f64 = PI - 0.05;
/// Below this turn (rad) a curve counts as straight.
const STRAIGHT: f64 = 1e-6;
/// Share of the turn taken by both transition curves together.
const TRANSITION_SHARE: f64 = 0.5;
/// Largest turn of one transition curve (rad).
const MAX_TRANSITION: f64 = 0.35;

/// Arc from `start` that keeps its heading and ends at `to`. Empty if the arc would turn
/// more than [`MAX_TURN`] or `to` is the start.
pub fn tangent_arc(start: Pose, to: [f64; 2]) -> Vec<Element> {
    let (dx, dz) = (to[0] - start.x, to[1] - start.z);
    let chord = dx.hypot(dz);
    if chord < 1e-6 {
        return Vec::new();
    }
    let phi = wrap(dz.atan2(dx) - start.h);
    if phi.abs() < STRAIGHT {
        return vec![Element::line(chord)];
    }
    if 2.0 * phi.abs() > MAX_TURN {
        return Vec::new();
    }
    let k = 2.0 * phi.sin() / chord;
    vec![Element::arc(2.0 * phi / k, k)]
}

/// Corner at `pi` between the straights from `a` and to `b`, rounded with the largest arc
/// (with transition curves) that fits both legs, at most `r_max` (0 = no limit). Returns the
/// start heading, the arc radius (INF when straight) and the elements; None if the legs are
/// too short or the corner folds back.
pub fn fillet(
    a: [f64; 2],
    pi: [f64; 2],
    b: [f64; 2],
    r_max: f64,
) -> Option<(f64, f64, Vec<Element>)> {
    let leg_a = (pi[0] - a[0]).hypot(pi[1] - a[1]);
    let leg_b = (b[0] - pi[0]).hypot(b[1] - pi[1]);
    if leg_a < 1e-6 || leg_b < 1e-6 {
        return None;
    }
    let h0 = (pi[1] - a[1]).atan2(pi[0] - a[0]);
    let delta = wrap((b[1] - pi[1]).atan2(b[0] - pi[0]) - h0);
    if delta.abs() < STRAIGHT {
        return Some((h0, f64::INFINITY, vec![Element::line(leg_a + leg_b)]));
    }
    if delta.abs() > MAX_TURN {
        return None;
    }
    let unit = corner(delta, 1.0);
    let t1 = tangent_length(&unit, delta);
    let mut r = leg_a.min(leg_b) / t1;
    if r_max > 0.0 {
        r = r.min(r_max);
    }
    let curve = corner(delta, r);
    let t = t1 * r;
    let mut els = Vec::with_capacity(5);
    if leg_a - t > 1e-6 {
        els.push(Element::line(leg_a - t));
    }
    els.extend(curve.into_iter().filter(|e| e.len > 1e-9));
    if leg_b - t > 1e-6 {
        els.push(Element::line(leg_b - t));
    }
    Some((h0, r, els))
}

/// Transition curve, arc, transition curve for turn `delta` at arc radius `r`.
fn corner(delta: f64, r: f64) -> Vec<Element> {
    let k = delta.signum() / r;
    let ts = (delta.abs() * TRANSITION_SHARE * 0.5).min(MAX_TRANSITION);
    let ls = 2.0 * r * ts;
    let lc = r * (delta.abs() - 2.0 * ts);
    vec![
        Element::spiral(ls, 0.0, k),
        Element::arc(lc, k),
        Element::spiral(ls, k, 0.0),
    ]
}

/// Distance from the start of the symmetric `curve` (turn `delta`) to the corner point.
fn tangent_length(curve: &[Element], delta: f64) -> f64 {
    let e = end(
        Pose {
            x: 0.0,
            z: 0.0,
            h: 0.0,
        },
        curve,
    );
    e.z / delta.sin()
}
