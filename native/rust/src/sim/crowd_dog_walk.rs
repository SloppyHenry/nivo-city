//! Where each dog walks: beside its owner on a longer leash, at its spot while
//! sniffing or marking, and never inside people or other dogs.

use std::collections::HashMap;

use super::crowd::Crowd;
use super::crowd_dogs::Act;
use super::crowd_social::{dot, norm, offset, sub};

/// Leash length (m); the dog never gets further from the hand.
pub const LEASH: f32 = 2.3;
/// Resting spot of the dog: ahead of and beside the owner (m).
pub const AHEAD: f32 = 0.7;
pub const SIDE: f32 = 0.85;
/// Dog speed relative to the owner, and the least it trots at (m/s).
const SPEED_FACTOR: f32 = 1.4;
const MIN_PACE: f32 = 0.7;
const SWIM_PACE: f32 = 1.5;
/// A curious dog leans toward another dog this near (m), by up to this much (m).
const CURIOUS_RANGE: f32 = 6.0;
const CURIOUS_LEAN: f32 = 1.0;
/// Room a dog keeps to people and to other dogs (m).
const PERSON_ROOM: f32 = 0.55;
const DOG_ROOM: f32 = 0.5;
const CELL: f32 = 2.0;

/// Moves every dog one step; runs after the people decided their pace.
pub fn walk(c: &mut Crowd, dt: f32, run: &[bool]) {
    let n = c.walkers.len();
    let at: Vec<[f32; 2]> = (0..n)
        .map(|i| {
            let o = offset(c, i);
            [c.walkers[i].pos[0] + o[0], c.walkers[i].pos[1] + o[1]]
        })
        .collect();
    let mut grid: HashMap<(i32, i32), Vec<(usize, bool)>> = HashMap::new();
    for (i, &p) in at.iter().enumerate() {
        grid.entry(cell(p)).or_default().push((i, false));
        if let Some(d) = c.walkers[i].dog.as_ref().filter(|d| d.placed) {
            grid.entry(cell(d.pos)).or_default().push((i, true));
        }
    }
    for (i, &go) in run.iter().enumerate().take(n) {
        let Some(d) = c.walkers[i].dog.as_ref().filter(|d| d.act != Act::Loose) else {
            continue;
        };
        if go || !d.placed {
            step_dog(c, i, dt, &at, &grid);
        }
    }
}

fn step_dog(
    c: &mut Crowd,
    i: usize,
    dt: f32,
    at: &[[f32; 2]],
    grid: &HashMap<(i32, i32), Vec<(usize, bool)>>,
) {
    let w = &c.walkers[i];
    let h = w.heading;
    let rest = [
        at[i][0] + h[0] * AHEAD + h[1] * SIDE,
        at[i][1] + h[1] * AHEAD - h[0] * SIDE,
    ];
    // In and out of the water it keeps up with its owner.
    let wet = w.hit.phase == super::crowd_hit::Phase::Water || w.hit.wet.ashore;
    let least = if wet { SWIM_PACE } else { MIN_PACE };
    let pace = ((w.speed * w.soc.pace) as f32).max(least) * SPEED_FACTOR * dt;
    let d = c.walkers[i].dog.as_ref().unwrap();
    let goal = if d.act == Act::Walk {
        lean(c, i, rest, grid)
    } else {
        d.target
    };
    let mut p = if d.placed {
        toward(d.pos, goal, pace)
    } else {
        rest
    };
    let push = room(c, i, p, h, at, grid);
    p = [p[0] + push[0] * 0.5, p[1] + push[1] * 0.5];
    let leash = sub(p, at[i]);
    if dot(leash, leash) > LEASH * LEASH {
        let l = norm(leash);
        p = [at[i][0] + l[0] * LEASH, at[i][1] + l[1] * LEASH];
    }
    let d = c.walkers[i].dog.as_mut().unwrap();
    d.pos = p;
    d.placed = true;
}

/// A curious dog pulls toward the nearest other dog in sight (the leash holds it).
fn lean(
    c: &Crowd,
    i: usize,
    rest: [f32; 2],
    grid: &HashMap<(i32, i32), Vec<(usize, bool)>>,
) -> [f32; 2] {
    if super::crowd_traits::dog(c.walkers[i].id) != super::crowd_traits::DogKind::Curious {
        return rest;
    }
    let (cx, cz) = cell(rest);
    let n = (CURIOUS_RANGE / CELL).ceil() as i32;
    let mut best: Option<([f32; 2], f32)> = None;
    for dx in -n..=n {
        for dz in -n..=n {
            for &(j, is_dog) in grid.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                if !is_dog || j == i {
                    continue;
                }
                let q = c.walkers[j].dog.as_ref().unwrap().pos;
                let d = dot(sub(q, rest), sub(q, rest));
                if d < CURIOUS_RANGE * CURIOUS_RANGE && best.is_none_or(|b| d < b.1) {
                    best = Some((q, d));
                }
            }
        }
    }
    let Some((q, d)) = best else {
        return rest;
    };
    let k = CURIOUS_LEAN * (1.0 - d.sqrt() / CURIOUS_RANGE);
    let to = norm(sub(q, rest));
    [rest[0] + to[0] * k, rest[1] + to[1] * k]
}

/// Push (xz) that gets the dog at `p` out of people and other dogs.
fn room(
    c: &Crowd,
    i: usize,
    p: [f32; 2],
    h: [f32; 2],
    at: &[[f32; 2]],
    grid: &HashMap<(i32, i32), Vec<(usize, bool)>>,
) -> [f32; 2] {
    let mut push = [0.0f32; 2];
    let (cx, cz) = cell(p);
    for dx in -1..=1 {
        for dz in -1..=1 {
            for &(j, is_dog) in grid.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                if j == i && is_dog {
                    continue;
                }
                let (q, room) = match is_dog {
                    true => (c.walkers[j].dog.as_ref().unwrap().pos, DOG_ROOM),
                    false => (at[j], PERSON_ROOM),
                };
                let rel = sub(p, q);
                let d2 = dot(rel, rel);
                if d2 < room * room {
                    let gap = room - d2.sqrt();
                    let away = if d2 > 1e-6 { norm(rel) } else { [h[1], -h[0]] };
                    push = [push[0] + away[0] * gap, push[1] + away[1] * gap];
                }
            }
        }
    }
    push
}

pub(crate) fn toward(from: [f32; 2], to: [f32; 2], step: f32) -> [f32; 2] {
    let rel = sub(to, from);
    let l = dot(rel, rel).sqrt();
    if l <= step {
        return to;
    }
    [from[0] + rel[0] / l * step, from[1] + rel[1] / l * step]
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn toward_stops_at_goal() {
        assert_eq!(toward([0.0, 0.0], [1.0, 0.0], 5.0), [1.0, 0.0]);
        assert_eq!(toward([0.0, 0.0], [4.0, 0.0], 1.0), [1.0, 0.0]);
    }
}
