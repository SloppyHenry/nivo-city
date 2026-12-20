//! Dogs on the leash: two dogs meeting may stop and sniff each other, depending on what
//! kind of dogs they are ([`crowd_traits::dog`]); their owners step aside, face each
//! other and, if they know each other or like to talk, chat; the less patient one ends it
//! and the leash pulls the dog on. Yappers bark at other dogs, curious dogs sniff at
//! posts and at people sitting nearby, and passing a tree or a lamp a dog sometimes marks
//! it while the owner waits. Only owners who lead themselves; their group waits with
//! them. The dog's body follows in GDScript (`Dog`), this decides.

use std::collections::HashMap;

use super::crowd::{Crowd, State};
use super::crowd_chat::Kind as Aside;
use super::crowd_places::Pose;
use super::crowd_social::{dot, norm, offset, sub};
use super::crowd_traits::{self, DogKind};

/// Owners closer than this (m) can let their dogs sniff (the dogs pull toward each other
/// from there); chance per encounter by kind of dog (both averaged).
pub const SNIFF_RANGE: f32 = 4.0;
pub const SNIFF_TIME: (f64, f64) = (3.0, 7.0);
/// Chance that one of two sniffing dogs barks (more with a yapper).
pub const SNIFF_BARK: f64 = 0.3;
/// A dog sniffing at a post it does not mark, or at someone sitting (m, s).
const NOSE_RANGE: f32 = 1.6;
const NOSE_TIME: (f64, f64) = (1.2, 2.5);
pub const BARK_TIME: f32 = 0.7;
/// Tree or lamp within this distance (m) of the owner; chance per passing; duration (s).
pub const MARK_RANGE: f32 = 1.4;
pub const MARK_CHANCE: f64 = 0.2;
pub const MARK_TIME: f32 = 2.5;
/// Chance to sniff another dog, to bark at one passing by, to sniff a post not marked or
/// a person sitting nearby.
fn sniff_chance(k: DogKind) -> f64 {
    match k {
        DogKind::Curious => 0.6,
        DogKind::Calm => 0.12,
        DogKind::Yapper => 0.35,
    }
}

fn pass_bark(k: DogKind) -> f64 {
    match k {
        DogKind::Yapper => 0.6,
        DogKind::Curious => 0.1,
        DogKind::Calm => 0.02,
    }
}

fn nose_chance(k: DogKind) -> f64 {
    match k {
        DogKind::Curious => 0.25,
        DogKind::Yapper => 0.08,
        DogKind::Calm => 0.03,
    }
}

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

    /// All points within `range` (at most [`CELL`]) of `at`.
    pub fn within(&self, at: [f32; 2], range: f32) -> impl Iterator<Item = [f32; 2]> + '_ {
        let (cx, cz) = cell(at);
        (-1..=1)
            .flat_map(move |dx| (-1..=1).map(move |dz| (cx + dx, cz + dz)))
            .flat_map(move |c| self.cells.get(&c).into_iter().flatten())
            .map(move |&k| self.points[k as usize])
            .filter(move |&p| {
                let d = sub(p, at);
                dot(d, d) < range * range
            })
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
        let free = free && w.stop.is_none();
        if free
            && w.dog.as_ref().is_some_and(|d| d.rest <= 0.0)
            && !meet(c, i, &owners, &at)
            && !nose(c, i, at[i])
        {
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
        if c.walkers[j].state != State::Walk || c.walkers[j].stop.is_some() {
            continue;
        }
        c.walkers[i].dog.as_mut().unwrap().met = id_j;
        c.walkers[j].dog.as_mut().unwrap().met = id_i;
        let (ki, kj) = (crowd_traits::dog(id_i), crowd_traits::dog(id_j));
        if c.rng.randf() >= (sniff_chance(ki) + sniff_chance(kj)) * 0.5 {
            // Passing by: a yapper barks at the other dog.
            for (k, kind) in [(i, ki), (j, kj)] {
                if c.rng.randf() < pass_bark(kind) {
                    c.walkers[k].dog.as_mut().unwrap().bark_left = BARK_TIME;
                }
            }
            continue;
        }
        sniff(c, i, j, at);
        return true;
    }
    false
}

/// The dogs of `i` and `j` sniff each other; the owners step aside and wait (or chat).
fn sniff(c: &mut Crowd, i: usize, j: usize, at: &[[f32; 2]]) {
    let (id_i, id_j) = (c.walkers[i].id, c.walkers[j].id);
    let (ti, tj) = (crowd_traits::of(id_i), crowd_traits::of(id_j));
    let base = c.rng.randf_range(SNIFF_TIME.0, SNIFF_TIME.1) as f32;
    // The less patient owner ends it.
    let time = base * (0.6 + 0.8 * ti.patience.min(tj.patience));
    let rel = sub(at[j], at[i]);
    let mid = [(at[i][0] + at[j][0]) * 0.5, (at[i][1] + at[j][1]) * 0.5];
    let dir = norm(rel);
    let yappers = [i, j].map(|k| crowd_traits::dog(c.walkers[k].id) == DogKind::Yapper);
    let bark = SNIFF_BARK + 0.3 * yappers.iter().filter(|&&y| y).count() as f64;
    let barker = (c.rng.randf() < bark).then(|| match yappers {
        [true, false] => i,
        [false, true] => j,
        _ if c.rng.randf() < 0.5 => i,
        _ => j,
    });
    let bark_at = c.rng.randf_range(0.5, (time - 0.5).max(0.6) as f64) as f32;
    for (k, sign) in [(i, -1.0f32), (j, 1.0)] {
        let d = c.walkers[k].dog.as_mut().unwrap();
        d.act = Act::Sniff;
        d.left = time;
        d.target = [mid[0] + dir[0] * NOSE * sign, mid[1] + dir[1] * NOSE * sign];
        d.bark_in = if barker == Some(k) { bark_at } else { -1.0 };
    }
    let talk = crowd_traits::know(id_i, id_j) || ti.social.min(tj.social) > 0.6;
    if super::crowd_meet::chat(c, i, j, Aside::Dog, Some(time)) && !talk {
        for k in [i, j] {
            if let Some(s) = c.walkers[k].stop.as_mut() {
                s.pose = Pose::Stand;
            }
        }
    }
}

/// A curious dog sniffs at someone sitting close by (once per person).
fn nose(c: &mut Crowd, i: usize, at: [f32; 2]) -> bool {
    let kind = crowd_traits::dog(c.walkers[i].id);
    let sitter = (0..c.walkers.len()).find(|&j| {
        let d = sub(c.walkers[j].pos, at);
        j != i
            && dot(d, d) < NOSE_RANGE * NOSE_RANGE
            && super::crowd_visits::pose(c, j).0 == Pose::Sit
    });
    let Some(j) = sitter else {
        return false;
    };
    let id = c.walkers[j].id;
    if c.walkers[i].dog.as_ref().unwrap().met == id {
        return false;
    }
    c.walkers[i].dog.as_mut().unwrap().met = id;
    if c.rng.randf() >= nose_chance(kind) {
        return false;
    }
    let p = c.walkers[j].pos;
    let back = norm(sub(at, p));
    let time = c.rng.randf_range(NOSE_TIME.0, NOSE_TIME.1) as f32;
    let d = c.walkers[i].dog.as_mut().unwrap();
    d.act = Act::Sniff;
    d.left = time;
    d.target = [p[0] + back[0] * 0.45, p[1] + back[1] * 0.45];
    true
}

/// Tree or lamp next to the owner: roll once per post whether the dog marks it.
fn mark(c: &mut Crowd, i: usize, at: [f32; 2]) {
    let k = c.posts.near(at, MARK_RANGE);
    if k < 0 || c.walkers[i].dog.as_ref().unwrap().post == k {
        return;
    }
    c.walkers[i].dog.as_mut().unwrap().post = k;
    let roll = c.rng.randf();
    let kind = crowd_traits::dog(c.walkers[i].id);
    // Marks it, or at least has a quick sniff.
    let (act, time) = if roll < MARK_CHANCE {
        (Act::Mark, MARK_TIME)
    } else if roll < MARK_CHANCE + nose_chance(kind) {
        (
            Act::Sniff,
            c.rng.randf_range(NOSE_TIME.0, NOSE_TIME.1) as f32,
        )
    } else {
        return;
    };
    let p = c.posts.points[k as usize];
    let back = norm(sub(at, p));
    let d = c.walkers[i].dog.as_mut().unwrap();
    d.act = act;
    d.left = time;
    d.target = [p[0] + back[0] * POST, p[1] + back[1] * POST];
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two curious dogs whose owners meet sniff each other; the owners step aside and
    /// stand facing each other, then walk on.
    #[test]
    fn owners_step_aside_while_dogs_sniff() {
        use super::super::crowd::Graph;
        use super::super::rng::GodotRng;
        let graph = Graph {
            nodes: (0..5).map(|k| [0.0, k as f32 * 15.0]).collect(),
            neighbors: (0..5i32)
                .map(|k| {
                    [k - 1, k + 1]
                        .into_iter()
                        .filter(|n| (0..5).contains(n))
                        .collect()
                })
                .collect(),
            ..Default::default()
        };
        let mut c = Crowd::new(graph, GodotRng::new(5));
        let ids: Vec<i64> = (0..400)
            .filter(|&id| crowd_traits::dog(id) == DogKind::Curious)
            .take(2)
            .collect();
        for (k, &id) in ids.iter().enumerate() {
            c.add(id, 1.3, if k == 0 { 1 } else { 3 });
            c.walkers[k].dog = Some(Dog::new());
        }
        let (mut sniffed, mut aside) = (0, 0);
        for _ in 0..60 * 40 {
            c.step(1.0 / 60.0, &[0, 0]);
            let both = (0..2).all(|k| busy(&c, k));
            sniffed += both as usize;
            aside += (both && c.walkers[0].stop.is_some() && c.walkers[1].stop.is_some()) as usize;
        }
        assert!(sniffed > 60, "dogs never sniffed ({sniffed})");
        assert!(aside > 30, "owners did not step aside ({aside})");
    }

    #[test]
    fn nearest_post_in_range() {
        let posts = Posts::new(vec![[0.0, 0.0], [5.0, 0.0], [1.5, 0.0]]);
        assert_eq!(posts.near([1.0, 0.0], 2.0), 2);
        assert_eq!(posts.near([20.0, 0.0], 2.0), -1);
    }
}
