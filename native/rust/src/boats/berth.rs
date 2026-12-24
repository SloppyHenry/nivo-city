//! A berth for the map editor: the free water next to a click, the boat along the bank.

use super::V2;
use super::hull::Around;
use std::f32::consts::{PI, TAU};

/// Search radius (m), its step and the number of headings tried over half a turn.
const RADIUS: f32 = 8.0;
const RING: f32 = 0.5;
const TURNS: usize = 24;

/// Nearest place and heading (rad) for a boat around `p`; None without enough water.
pub fn near(a: &Around, p: V2) -> Option<(V2, f32)> {
    for ring in 0..=(RADIUS / RING) as usize {
        let r = ring as f32 * RING;
        let n = (TAU * r / 1.5).ceil().max(1.0) as usize;
        let best = (0..n)
            .filter_map(|k| {
                let w = k as f32 / n as f32 * TAU;
                let q = [p[0] + w.sin() * r, p[1] + w.cos() * r];
                heading(a, q).map(|(yaw, room)| (q, yaw, room))
            })
            .max_by_key(|b| b.2);
        if let Some((q, yaw, _)) = best {
            return Some((q, yaw));
        }
    }
    None
}

/// Middle of the widest range of headings that fit at `p`, and how many fit.
fn heading(a: &Around, p: V2) -> Option<(f32, usize)> {
    let fits: Vec<bool> = (0..TURNS)
        .map(|i| a.fits(p, i as f32 / TURNS as f32 * PI))
        .collect();
    let all = fits.iter().filter(|f| **f).count();
    if all == 0 {
        return None;
    }
    if all == TURNS {
        let f = a.water.sample(p[0], p[1]).flow;
        return Some((if f == (0.0, 0.0) { 0.0 } else { f.0.atan2(f.1) }, all));
    }
    let run = |i: usize| (0..TURNS).take_while(|k| fits[(i + k) % TURNS]).count();
    let start = (0..TURNS).max_by_key(|i| run(*i)).unwrap_or(0);
    let middle = start as f32 + (run(start) as f32 - 1.0) * 0.5;
    Some(((middle / TURNS as f32 * PI).rem_euclid(PI), all))
}
