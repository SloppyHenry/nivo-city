//! Full street corners and doors: whoever walks toward a spot where many already stand or
//! come across stays a few metres back until it thins out, and nobody steps out of a door
//! into a crowd.

use std::collections::HashMap;

use super::crowd::{Crowd, State};
use super::crowd_places::Pose;
use super::crowd_social::offset;
use super::crowd_visits::{self, Phase, Stage};

/// A corner is full with this many people within this radius (m), counting the group
/// about to join.
const FULL: usize = 4;
const RADIUS: f32 = 3.6;
/// They stay back between these distances (m) from the corner; not all at the same spot,
/// but up to `SPREAD` further away, so that no new crowd forms there.
const BACK: (f32, f32) = (4.2, 7.5);
const SPREAD: f32 = 9.0;
/// Those on the crossing count this far (m) ahead.
const ACROSS: f32 = 13.0;
/// At most this long (s), then they go on anyway and don't stop again for a while (s).
const LONGEST: f32 = 35.0;
/// Even then not while more than this would stand there, up to this time (s).
const CAP: usize = 6;
const AT_LAST: f32 = 80.0;
const PAUSE: f32 = 6.0;
/// On the way, away from corners: with more than this many people this far (m) ahead one
/// lets them pass first, for a while at most (s); after that only a real crowd holds.
const TIGHT: usize = 5;
const AHEAD: f32 = 5.0;
const LET_PASS: f32 = 20.0;
/// Whoever leaves a building within this time (s) looks outside first.
const SOON: f32 = 0.5;

type Grid = HashMap<(i32, i32), Vec<[f32; 2]>>;

fn cell(p: [f32; 2]) -> (i32, i32) {
    (
        (p[0] / RADIUS).floor() as i32,
        (p[1] / RADIUS).floor() as i32,
    )
}

/// Visible people by patch.
fn people(c: &Crowd) -> Grid {
    let mut grid = Grid::new();
    for (i, w) in c.walkers.iter().enumerate() {
        if w.parked || w.mood.rides() || crowd_visits::indoors(c, i, 0.0) {
            continue;
        }
        let o = offset(c, i);
        let at = [w.pos[0] + o[0], w.pos[1] + o[1]];
        grid.entry(cell(at)).or_default().push(at);
    }
    grid
}

fn around(grid: &Grid, p: [f32; 2]) -> usize {
    let (cx, cz) = cell(p);
    let cells = (-1..=1).flat_map(|x| (-1..=1).map(move |z| (cx + x, cz + z)));
    cells
        .filter_map(|k| grid.get(&k))
        .flatten()
        .filter(|q| (q[0] - p[0]).hypot(q[1] - p[1]) < RADIUS)
        .count()
}

/// Whether `node` is a corner with a crossing.
fn corner(c: &Crowd, node: i32) -> bool {
    let near = c.graph.neighbors.get(node as usize);
    near.is_some_and(|l| {
        l.iter()
            .any(|&m| c.graph.crossings.contains_key(&(node.min(m), node.max(m))))
    })
}

/// A narrow spot people come together at: a corner (node) or a door (place).
type Spot = (bool, usize);

/// Somebody heading there: who goes first (crossing, walking, coming out), distance, index.
type Comer = (u8, f32, usize);

const CROSSING: u8 = 0;
const WALKING: u8 = 1;
const LEAVING: u8 = 2;

/// Where leader `i` is about to add to a crowd, and how.
fn comes(c: &Crowd, i: usize) -> Option<(Spot, Comer)> {
    let w = &c.walkers[i];
    if w.follow.is_some() || w.parked || w.stop.is_some() || w.hit.holds() {
        return None;
    }
    let reach = BACK.1 + SPREAD * (w.id % 4) as f32 / 3.0;
    let far = |p: [f32; 2]| (p[0] - w.pos[0]).hypot(p[1] - w.pos[1]);
    if let Some(v) = &w.visit {
        let door = (true, v.place);
        return match v.phase {
            _ if v.pose != Pose::Inside || v.stage != Stage::Plain => None,
            Phase::Go => Some((door, (WALKING, far(v.spot), i))).filter(|x| x.1.1 < BACK.1),
            Phase::Stay if v.left < SOON => Some((door, (LEAVING, 0.0, i))),
            _ => None,
        };
    }
    if !w.moving || w.target < 0 || w.state == State::Wait || !corner(c, w.target) {
        return None;
    }
    let (kind, reach) = match w.state {
        State::Cross => (CROSSING, ACROSS),
        _ => (WALKING, reach),
    };
    let node = w.target as usize;
    Some(((false, node), (kind, far(c.graph.nodes[node]), i))).filter(|x| x.1.1 < reach)
}

/// Whether leader `i`, walking along a sidewalk, would add to a crowd ahead. `coming`: where
/// those who may walk on will be, so that not several groups head for the last free room.
fn tight_ahead(c: &Crowd, i: usize, grid: &Grid, coming: &mut Grid) -> bool {
    let w = &c.walkers[i];
    let walks = w.follow.is_none() && !w.parked && w.moving && w.state == State::Walk;
    if !walks || w.visit.is_some() || w.stop.is_some() {
        return false;
    }
    let h = w.soc.hold;
    let p = [
        w.pos[0] + w.heading[0] * AHEAD,
        w.pos[1] + w.heading[1] * AHEAD,
    ];
    let party = w.party as usize;
    let there = around(grid, p) + around(coming, p) + party;
    let room = if (0.0..LET_PASS).contains(&h) {
        TIGHT
    } else {
        CAP
    };
    // Those in the middle of it walk on, otherwise it would never thin out.
    let patient = (-PAUSE..AT_LAST).contains(&h);
    let holds = patient && there > room && around(grid, w.pos) < there;
    if !holds {
        coming.entry(cell(p)).or_default().extend(vec![p; party]);
    }
    holds
}

/// Who has to stay back now: those on the crossing take their room first, then the nearest.
fn held(c: &Crowd) -> Vec<bool> {
    let mut coming: HashMap<Spot, Vec<Comer>> = HashMap::new();
    for (spot, comer) in (0..c.walkers.len()).filter_map(|i| comes(c, i)) {
        coming.entry(spot).or_default().push(comer);
    }
    let mut out = vec![false; c.walkers.len()];
    let grid = people(c);
    for ((door, k), mut list) in coming {
        let at = if door {
            c.places.list[k].spot
        } else {
            c.graph.nodes[k]
        };
        let mut n = around(&grid, at);
        list.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.total_cmp(&b.1)));
        for (kind, d, i) in list {
            let w = &c.walkers[i];
            let party = w.party as usize;
            let room = match w.soc.hold {
                h if h < -PAUSE || h >= AT_LAST => usize::MAX,
                h if h < 0.0 || h >= LONGEST => CAP,
                _ => FULL,
            };
            let can = kind == LEAVING || (kind == WALKING && d >= BACK.0);
            if can && n + party > room {
                out[i] = true;
            } else if kind == LEAVING || d >= RADIUS {
                n += party; // those nearer are counted already
            }
        }
    }
    let mut coming = Grid::new();
    for (i, o) in out.iter_mut().enumerate() {
        *o = *o || tight_ahead(c, i, &grid, &mut coming);
    }
    out
}

/// One step: who stays back (`soc.hold` above 0 is the time held, below 0 the pause).
pub fn step(c: &mut Crowd, dt: f32, run: &[bool]) {
    let held = held(c);
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        if !go {
            continue;
        }
        let w = &mut c.walkers[i];
        let hold = &mut w.soc.hold;
        *hold = match held[i] {
            true if *hold < 0.0 => LONGEST + dt, // only a real crowd holds them again
            true => *hold + dt,
            false if *hold >= AT_LAST => -2.0 * PAUSE,
            false if *hold > 0.0 => -PAUSE,
            false => (*hold + dt).min(0.0),
        };
        if let Some(v) = w.visit.as_mut().filter(|_| held[i])
            && v.phase == Phase::Stay
        {
            v.left = v.left.max(SOON * 0.9); // stays inside a moment longer
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::crowd_testcity::city;
    use super::*;

    #[test]
    fn a_full_corner_keeps_the_next_one_back_for_a_while() {
        let mut c = city(30, 12.0, 1);
        let corner = (0..c.graph.nodes.len() as i32)
            .find(|&n| super::corner(&c, n))
            .unwrap();
        let at = c.graph.nodes[corner as usize];
        for i in 0..30 {
            let w = &mut c.walkers[i];
            (w.follow, w.visit, w.stop, w.party) = (None, None, None, 1);
            (w.state, w.moving, w.target) = (State::Walk, true, corner);
            w.pos = if i < 9 { at } else { [at[0] + 500.0, at[1]] };
        }
        c.walkers[20].pos = [at[0] + 6.0, at[1]];
        let run = vec![true; 30];
        step(&mut c, 0.1, &run);
        assert!(c.walkers[20].soc.hold > 0.0, "stays back");
        assert_eq!(c.walkers[25].soc.hold, 0.0, "far away walks on");
        let goes = (0..900).any(|_| {
            step(&mut c, 0.1, &run);
            c.walkers[20].soc.hold < 0.0
        });
        assert!(goes, "goes on after a while");
    }

    #[test]
    fn people_let_a_crowd_on_the_way_pass() {
        let mut c = city(30, 12.0, 1);
        for i in 0..30 {
            let w = &mut c.walkers[i];
            (w.follow, w.visit, w.stop, w.party) = (None, None, None, 1);
            (w.state, w.moving, w.target) = (State::Walk, true, -1);
            w.heading = [0.0, 1.0];
            w.pos = [500.0 + (i % 3) as f32, if i < 7 { 500.0 } else { 600.0 }];
        }
        c.walkers[20].pos = [500.0, 495.0];
        step(&mut c, 0.1, &[true; 30]);
        assert!(c.walkers[20].soc.hold > 0.0, "lets them pass");
        assert_eq!(c.walkers[0].soc.hold, 0.0, "the crowd itself walks on");
    }
}
