//! Every bay of the known sites can be stood in and reached on foot, ramps are free.

use std::collections::{HashMap, HashSet, VecDeque};

use serde::Deserialize;

use super::*;
use crate::solid::grid::{Figure, Solids};

const SITES: &str = include_str!("../parking/parking_sites.json");
const FIGURE: Figure = Figure {
    wall: 0.4,
    thing: 0.3,
};
const HOME: V3 = [100.0, 2.0, -50.0];

#[derive(Deserialize)]
struct Bay {
    id: String,
    at: [f32; 2],
    out: [f32; 2],
    floor: f32,
    laenge: f32,
}

#[derive(Deserialize)]
struct Site {
    felder: Vec<Bay>,
}

/// The sites with levels; the drive-in is a yard on the ground.
fn sites() -> HashMap<String, Site> {
    let mut all: HashMap<String, Site> = serde_json::from_str(SITES).unwrap();
    all.retain(|model, _| model.starts_with("parken/"));
    assert_eq!(all.len(), 7);
    all
}

fn built(model: &str) -> (Decks, Solids, Place) {
    let place = Place::new(HOME, 0.7);
    let mut decks = Decks::default();
    assert!(decks.add(model, place), "{model} has no floors");
    let mut solids = Solids::default();
    for w in &decks.walls {
        let ends = [w.a, w.b].map(|p| [p[0], w.foot, p[1]]);
        solids.add_line(&ends, 0.02, w.top - w.foot);
    }
    (decks, solids, place)
}

#[test]
fn a_car_fits_into_every_bay() {
    for (model, site) in sites() {
        let (decks, solids, place) = built(&model);
        for b in &site.felder {
            let [x, z] = place.flat(b.at);
            let y = HOME[1] + b.floor;
            let found = decks.height(x, z, y, 0.3, 0.3);
            assert!(
                found.is_some_and(|f| (f - y).abs() < 0.12),
                "{model} {}: floor {found:?} instead of {y}",
                b.id
            );
            let [ex, ez] = place.flat([b.at[0] + b.out[0], b.at[1] + b.out[1]]);
            let yaw = (ex - x).atan2(ez - z);
            let half = [1.15, (b.laenge * 0.5 - 0.2).min(2.65)];
            let hit = solids.bump([x, z], yaw, half, y);
            assert!(hit.is_none(), "{model} {}: {hit:?}", b.id);
        }
    }
}

#[test]
fn levels_lie_above_each_other() {
    let (decks, ..) = built("parken/park_garage_multi");
    let [x, z] = Place::new(HOME, 0.7).flat([0.0, -4.0]);
    for level in 0..5 {
        let y = HOME[1] + 0.05 + 3.5 * level as f32;
        let found = decks.height(x, z, y + 0.4, 0.45, 2.5).unwrap();
        assert!((found - y).abs() < 0.02, "level {level}: {found}");
    }
    assert_eq!(decks.height(x + 200.0, z, 2.0, 1.0, 1.0), None);
    let (low, high) = ([x, HOME[1] + 1.5, z], [x, HOME[1] + 6.0, z + 0.01]);
    let share = decks.free_share(low, high);
    assert!(
        (0.2..0.5).contains(&share),
        "the ceiling stops the camera: {share}"
    );
    assert_eq!(decks.free_share(low, [x + 0.5, low[1], z]), 1.0);
}

/// Everything a figure reaches from `start` (model frame) in steps of a quarter metre: the
/// heights per cell, relative to the site.
fn on_foot(decks: &Decks, solids: &Solids, place: Place, start: V3) -> HashSet<(i32, i32, i32)> {
    const N: f32 = 4.0;
    let mut seen = HashSet::new();
    let mut todo = VecDeque::from([(
        (start[0] * N).round() as i32,
        (start[2] * N).round() as i32,
        start[1],
    )]);
    while let Some((i, j, y)) = todo.pop_front() {
        if !seen.insert((i, j, (y * 2.0).round() as i32)) {
            continue;
        }
        for (di, dj) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let at = |i: i32, j: i32| place.flat([i as f32 / N, j as f32 / N]);
            let (p, q) = (at(i, j), at(i + di, j + dj));
            let end = solids.walk(p, q, y + HOME[1], FIGURE, &[]);
            if (end[0] - q[0]).hypot(end[1] - q[1]) > 0.02 {
                continue;
            }
            if let Some(h) = decks.height(q[0], q[1], y + HOME[1], 0.6, 2.5) {
                todo.push_back((i + di, j + dj, h - HOME[1]));
            }
        }
    }
    seen
}

#[test]
fn every_bay_is_reached_on_foot() {
    for (model, site) in sites() {
        let (decks, solids, place) = built(&model);
        let b = &site.felder[0];
        let seen = on_foot(&decks, &solids, place, [b.at[0], b.floor, b.at[1]]);
        for b in &site.felder {
            let y = (b.floor * 2.0).round() as i32;
            let (i, j) = (
                (b.at[0] * 4.0).round() as i32,
                (b.at[1] * 4.0).round() as i32,
            );
            let found = (-2..=2).any(|a| (-2..=2).any(|c| seen.contains(&(i + a, j + c, y))));
            assert!(found, "{model} {}: nobody gets there", b.id);
        }
    }
}
