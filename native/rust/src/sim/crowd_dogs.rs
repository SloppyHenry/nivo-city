//! Dogs on the leash: two dogs meeting sometimes stop and sniff each other (both owners
//! wait until they are done), now and then one barks, and passing a tree or a lamp a dog
//! sometimes marks it while the owner waits. Only owners who lead themselves; their group
//! waits with them. The dog's body follows in GDScript (`Dog`), this decides.

use std::collections::HashMap;

use super::crowd::{Crowd, State};
use super::crowd_social::{dot, norm, offset, sub};

/// Owners closer than this (m) can let their dogs sniff; chance per encounter.
pub const SNIFF_RANGE: f32 = 2.8;
pub const SNIFF_CHANCE: f64 = 0.35;
pub const SNIFF_TIME: (f64, f64) = (3.0, 7.0);
/// Chance that one of two sniffing dogs barks, or one dog when they only pass.
pub const SNIFF_BARK: f64 = 0.45;
pub const PASS_BARK: f64 = 0.15;
pub const BARK_TIME: f32 = 0.7;
/// Tree or lamp within this distance (m) of the owner; chance per passing; duration (s).
pub const MARK_RANGE: f32 = 1.4;
pub const MARK_CHANCE: f64 = 0.2;
pub const MARK_TIME: f32 = 2.5;
/// Rest after sniffing or marking (s), so it stays an occasional sight.
pub const SNIFF_REST: f32 = 40.0;
pub const MARK_REST: f32 = 30.0;
/// Nose distance from the meeting point, distance of the dog from the marked post (m).
const NOSE: f32 = 0.3;
const POST: f32 = 0.35;
const CELL: f32 = 4.0;

/// What a dog is doing.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum Act {
    #[default]
    Walk = 0,
    Sniff = 1,
    Mark = 2,
}

/// Dog of one person.
#[derive(Clone, Debug, Default)]
pub struct Dog {
    pub act: Act,
    pub left: f32,
    /// Where the dog stands for the act (xz).
    pub target: [f32; 2],
    pub bark_left: f32,
    /// Seconds until a planned bark during sniffing (negative = none).
    pub bark_in: f32,
    pub rest: f32,
    /// Last owner met and last post passed (rolled once each).
    pub met: i64,
    pub post: i32,
    /// Where the dog is (xz) and whether it was placed yet.
    pub pos: [f32; 2],
    pub placed: bool,
}

impl Dog {
    pub fn new() -> Self {
        Self {
            bark_in: -1.0,
            met: -1,
            post: -1,
            ..Default::default()
        }
    }
}

/// Trees and lamps the dogs can mark, in cells for a quick search.
#[derive(Default)]
pub struct Posts {
    pub points: Vec<[f32; 2]>,
    cells: HashMap<(i32, i32), Vec<i32>>,
}

impl Posts {
    pub fn new(points: Vec<[f32; 2]>) -> Self {
        let mut cells: HashMap<(i32, i32), Vec<i32>> = HashMap::new();
        for (k, p) in points.iter().enumerate() {
            cells.entry(cell(*p)).or_default().push(k as i32);
        }
        Self { points, cells }
    }

    /// Nearest post within `range` of `at`; -1 if none.
    fn near(&self, at: [f32; 2], range: f32) -> i32 {
        let (cx, cz) = cell(at);
        let mut best = (-1, range * range);
        for dx in -1..=1 {
            for dz in -1..=1 {
                for &k in self.cells.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                    let d = sub(self.points[k as usize], at);
                    if dot(d, d) < best.1 {
                        best = (k, dot(d, d));
                    }
                }
            }
        }
        best.0
    }
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

/// Runs after making room: dogs decide, owners in an act stand still.
pub fn step(c: &mut Crowd, delta: f64, run: &[bool]) {
    let dt = delta as f32;
    let at: Vec<[f32; 2]> = (0..c.walkers.len())
        .map(|i| {
            let o = offset(c, i);
            [c.walkers[i].pos[0] + o[0], c.walkers[i].pos[1] + o[1]]
        })
        .collect();
    let owners: Vec<usize> = (0..c.walkers.len())
        .filter(|&i| run[i] && c.walkers[i].dog.is_some() && c.walkers[i].follow.is_none())
        .collect();
    for &i in &owners {
        let busy = tick(c, i, dt);
        let w = &c.walkers[i];
        let free = !busy && w.state == State::Walk && w.moving;
        if free && w.dog.as_ref().is_some_and(|d| d.rest <= 0.0) && !meet(c, i, &owners, &at) {
            mark(c, i, at[i]);
        }
        if c.walkers[i]
            .dog
            .as_ref()
            .is_some_and(|d| d.act != Act::Walk)
        {
            c.walkers[i].soc.pace = 0.0;
        }
    }
}

/// Whether the dog of `i` is sniffing or marking (its owner stands still).
pub fn busy(c: &Crowd, i: usize) -> bool {
    c.walkers[i]
        .dog
        .as_ref()
        .is_some_and(|d| d.act != Act::Walk)
}

/// Timers of the dog of `i`; true while it is sniffing or marking.
fn tick(c: &mut Crowd, i: usize, dt: f32) -> bool {
    let d = c.walkers[i].dog.as_mut().unwrap();
    d.bark_left = (d.bark_left - dt).max(0.0);
    d.rest = (d.rest - dt).max(0.0);
    if d.bark_in >= 0.0 {
        d.bark_in -= dt;
        if d.bark_in < 0.0 {
            d.bark_left = BARK_TIME;
        }
    }
    if d.act == Act::Walk {
        return false;
    }
    d.left -= dt;
    if d.left <= 0.0 {
        d.rest = if d.act == Act::Sniff {
            SNIFF_REST
        } else {
            MARK_REST
        };
        d.act = Act::Walk;
        return false;
    }
    true
}

/// Another free dog owner close by: roll once per encounter whether the dogs sniff.
fn meet(c: &mut Crowd, i: usize, owners: &[usize], at: &[[f32; 2]]) -> bool {
    for &j in owners {
        if j == i {
            continue;
        }
        let rel = sub(at[j], at[i]);
        if dot(rel, rel) > SNIFF_RANGE * SNIFF_RANGE {
            continue;
        }
        let (id_i, id_j) = (c.walkers[i].id, c.walkers[j].id);
        let dj = c.walkers[j].dog.as_ref().unwrap();
        if c.walkers[i].dog.as_ref().unwrap().met == id_j || dj.act != Act::Walk || dj.rest > 0.0 {
            continue;
        }
        c.walkers[i].dog.as_mut().unwrap().met = id_j;
        c.walkers[j].dog.as_mut().unwrap().met = id_i;
        if c.rng.randf() >= SNIFF_CHANCE {
            if c.rng.randf() < PASS_BARK {
                c.walkers[i].dog.as_mut().unwrap().bark_left = BARK_TIME;
            }
            continue;
        }
        let time = c.rng.randf_range(SNIFF_TIME.0, SNIFF_TIME.1) as f32;
        let mid = [(at[i][0] + at[j][0]) * 0.5, (at[i][1] + at[j][1]) * 0.5];
        let dir = norm(rel);
        let barker = (c.rng.randf() < SNIFF_BARK).then(|| if c.rng.randf() < 0.5 { i } else { j });
        let bark_at = c.rng.randf_range(0.5, (time - 0.5).max(0.6) as f64) as f32;
        for (k, sign) in [(i, -1.0f32), (j, 1.0)] {
            let d = c.walkers[k].dog.as_mut().unwrap();
            d.act = Act::Sniff;
            d.left = time;
            d.target = [mid[0] + dir[0] * NOSE * sign, mid[1] + dir[1] * NOSE * sign];
            d.bark_in = if barker == Some(k) { bark_at } else { -1.0 };
        }
        return true;
    }
    false
}

/// Tree or lamp next to the owner: roll once per post whether the dog marks it.
fn mark(c: &mut Crowd, i: usize, at: [f32; 2]) {
    let k = c.posts.near(at, MARK_RANGE);
    if k < 0 || c.walkers[i].dog.as_ref().unwrap().post == k {
        return;
    }
    c.walkers[i].dog.as_mut().unwrap().post = k;
    if c.rng.randf() >= MARK_CHANCE {
        return;
    }
    let p = c.posts.points[k as usize];
    let back = norm(sub(at, p));
    let d = c.walkers[i].dog.as_mut().unwrap();
    d.act = Act::Mark;
    d.left = MARK_TIME;
    d.target = [p[0] + back[0] * POST, p[1] + back[1] * POST];
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nearest_post_in_range() {
        let posts = Posts::new(vec![[0.0, 0.0], [5.0, 0.0], [1.5, 0.0]]);
        assert_eq!(posts.near([1.0, 0.0], 2.0), 2);
        assert_eq!(posts.near([20.0, 0.0], 2.0), -1);
    }
}
