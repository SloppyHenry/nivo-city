//! Stopping by: a person walking past a place may step off their path to it, stay a
//! while (inside, seated, standing) and then return to where they left the path.

use super::crowd::{Crowd, Graph, State, Walker};
use super::crowd_dogs;
use super::crowd_places::{Kind, Place, Places, Pose, classify, rule};
use super::crowd_routine;

/// How far away (m) a place catches the eye (a shop or pub from further), and how often
/// (s) people look around.
const RANGE: f32 = 7.0;
const RANGE_INSIDE: f32 = 14.0;
const CHECK_EVERY: f32 = 1.0;
/// Chance per check and unit of pull to stop by.
const CHANCE: f32 = 0.035;
/// After a stop people walk on this long (s) before stopping again.
const REST: (f32, f32) = (25.0, 60.0);
/// Close enough (m) to count as arrived.
const ARRIVE: f32 = 0.08;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Go,
    Stay,
    Back,
}

#[derive(Clone, Debug)]
pub struct Visit {
    pub place: usize,
    pub phase: Phase,
    pub left: f32,
    pub rest_after: f32,
    /// Where the person left their path, and their spot at the place.
    pub back: [f32; 2],
    pub spot: [f32; 2],
}

/// Places from model names and `x, z, facing x, facing z` per model; models of no
/// [`Kind`] are skipped. Visitors stand on the sidewalk side of the place.
pub fn places(models: &[String], data: &[f32], graph: &Graph) -> Vec<Place> {
    let mut out = Vec::new();
    for (k, m) in models.iter().enumerate() {
        let (Some(kind), Some(d)) = (classify(m), data.get(k * 4..k * 4 + 4)) else {
            continue;
        };
        let pos = [d[0], d[1]];
        let Some(ni) = nearest(graph, pos) else {
            continue;
        };
        let node = graph.nodes[ni];
        let rel = [node[0] - pos[0], node[1] - pos[1]];
        let dist = (rel[0] * rel[0] + rel[1] * rel[1]).sqrt().max(1e-3);
        let to_walk = [rel[0] / dist, rel[1] / dist];
        let facing = if d[2] * d[2] + d[3] * d[3] > 0.01 {
            [d[2], d[3]]
        } else {
            to_walk
        };
        let (spot, face) = match (kind, rule(kind).pose) {
            (_, Pose::Inside) => {
                let s = dist.min(3.0) * 0.5;
                (
                    [node[0] - to_walk[0] * s, node[1] - to_walk[1] * s],
                    [-to_walk[0], -to_walk[1]],
                )
            }
            (Kind::Stop, _) | (_, Pose::Sit) => {
                let s = if kind == Kind::Stop { 0.7 } else { 0.1 };
                ([pos[0] + facing[0] * s, pos[1] + facing[1] * s], facing)
            }
            _ => (
                [pos[0] + to_walk[0] * 0.8, pos[1] + to_walk[1] * 0.8],
                [-to_walk[0], -to_walk[1]],
            ),
        };
        out.push(Place {
            kind,
            spot,
            face,
            users: 0,
            node: ni as i32,
        });
    }
    out
}

fn nearest(graph: &Graph, p: [f32; 2]) -> Option<usize> {
    let d = |a: &[f32; 2]| (a[0] - p[0]).powi(2) + (a[1] - p[1]).powi(2);
    (0..graph.nodes.len()).min_by(|&a, &b| d(&graph.nodes[a]).total_cmp(&d(&graph.nodes[b])))
}

/// Walking people who are free now and then look around and may stop by a place.
pub fn decide(c: &mut Crowd, dt: f32, run: &[bool]) {
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        let w = &c.walkers[i];
        if !go || w.follow.is_some() || w.visit.is_some() || w.state != State::Walk || !w.moving {
            continue;
        }
        if crowd_dogs::busy(c, i) || crowd_routine::on_plan(c, i) {
            continue;
        }
        let w = &mut c.walkers[i];
        w.visit_rest -= dt;
        if w.visit_rest > 0.0 {
            continue;
        }
        w.visit_rest = CHECK_EVERY;
        let at = w.pos;
        let options: Vec<(usize, f32)> = c
            .places
            .near(at, RANGE_INSIDE)
            .filter(|&k| {
                let p = &c.places.list[k];
                let r = rule(p.kind);
                let reach = if r.pose == Pose::Inside {
                    RANGE_INSIDE
                } else {
                    RANGE
                };
                let d = [p.spot[0] - at[0], p.spot[1] - at[1]];
                p.users < r.cap && d[0] * d[0] + d[1] * d[1] <= reach * reach
            })
            .map(|k| (k, c.places.weight(k)))
            .filter(|&(_, wt)| wt > 0.0)
            .collect();
        let total: f32 = options.iter().map(|o| o.1).sum();
        if total <= 0.0 || c.rng.randf() as f32 >= 1.0 - libm::expf(-total * CHANCE) {
            continue;
        }
        let mut pick = c.rng.randf() as f32 * total;
        let k = options
            .iter()
            .find(|o| {
                pick -= o.1;
                pick <= 0.0
            })
            .map_or(options[0].0, |o| o.0);
        book(c, i, k);
    }
}

pub(super) fn book(c: &mut Crowd, i: usize, k: usize) {
    let r = rule(c.places.list[k].kind);
    let left = c.rng.randf_range(r.stay.0 as f64, r.stay.1 as f64) as f32;
    let rest_after = c.rng.randf_range(REST.0 as f64, REST.1 as f64) as f32;
    let p = &mut c.places.list[k];
    let seat = p.users as f32 - (r.cap as f32 - 1.0) * 0.5;
    let gap = if r.pose == Pose::Sit { 0.5 } else { 0.4 };
    let side = [p.face[1], -p.face[0]];
    let spot = [
        p.spot[0] + side[0] * seat * gap,
        p.spot[1] + side[1] * seat * gap,
    ];
    p.users += 1;
    let w = &mut c.walkers[i];
    w.visit = Some(Visit {
        place: k,
        phase: Phase::Go,
        left,
        rest_after,
        back: w.pos,
        spot,
    });
}

/// One step of a person on a visit (instead of walking the path).
pub fn walk(w: &mut Walker, delta: f64, places: &mut Places, graph: &Graph) {
    let Some(mut v) = w.visit.take() else {
        return;
    };
    let dt = delta as f32;
    let speed = (w.speed * w.soc.pace) as f32 * dt;
    match v.phase {
        Phase::Go | Phase::Back => {
            let to = if v.phase == Phase::Go { v.spot } else { v.back };
            if step(w, to, speed) {
                if v.phase == Phase::Back {
                    places.list[v.place].users = places.list[v.place].users.saturating_sub(1);
                    w.visit_rest = v.rest_after;
                    let t = graph.nodes[w.target as usize];
                    let d = [t[0] - w.pos[0], t[1] - w.pos[1]];
                    let l = (d[0] * d[0] + d[1] * d[1]).sqrt();
                    if l > 1e-3 {
                        w.heading = [d[0] / l, d[1] / l];
                    }
                    return;
                }
                v.phase = Phase::Stay;
                w.moving = false;
                w.heading = places.list[v.place].face;
            }
        }
        Phase::Stay => {
            w.moving = false;
            v.left -= dt;
            if v.left <= 0.0 {
                v.phase = Phase::Back;
            }
        }
    }
    w.visit = Some(v);
}

/// Walks toward `to`; true when there.
fn step(w: &mut Walker, to: [f32; 2], speed: f32) -> bool {
    w.moving = true;
    let d = [to[0] - w.pos[0], to[1] - w.pos[1]];
    let l = (d[0] * d[0] + d[1] * d[1]).sqrt();
    if l <= speed.max(ARRIVE) {
        w.pos = to;
        return true;
    }
    w.heading = [d[0] / l, d[1] / l];
    w.pos = [
        w.pos[0] + w.heading[0] * speed,
        w.pos[1] + w.heading[1] * speed,
    ];
    false
}

/// Pose and facing of person `i` (companions stand beside a seated leader).
pub fn pose(c: &Crowd, i: usize) -> (Pose, [f32; 2]) {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    let Some(v) = c.walkers[lead]
        .visit
        .as_ref()
        .filter(|v| v.phase == Phase::Stay)
    else {
        return (Pose::None, [0.0, 1.0]);
    };
    let p = &c.places.list[v.place];
    let pose = rule(p.kind).pose;
    let pose = if lead != i && pose != Pose::Inside {
        Pose::Stand
    } else {
        pose
    };
    (pose, p.face)
}

/// Whether `i` (or its leader) is at a place right now; they keep still.
pub fn staying(c: &Crowd, i: usize) -> bool {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    c.walkers[lead]
        .visit
        .as_ref()
        .is_some_and(|v| v.phase == Phase::Stay)
}

/// Frees the place of a person who is moved or regrouped mid-visit.
pub fn cancel(c: &mut Crowd, i: usize) {
    if let Some(v) = c.walkers[i].visit.take() {
        let p = &mut c.places.list[v.place];
        p.users = p.users.saturating_sub(1);
    }
}

#[cfg(test)]
mod tests {
    use super::super::crowd::{Crowd, Graph};
    use super::super::crowd_places::Places;
    use super::super::rng::GodotRng;
    use super::*;

    /// People walking up and down a street with a pub go in, stay and come out again.
    #[test]
    fn people_go_into_a_pub_and_come_out() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [0.0, 40.0]],
            neighbors: vec![vec![1], vec![0]],
            crossings: Default::default(),
            sidewalk_y: 0.0,
        };
        let list = places(
            &["altstadt/haus_bar".to_string()],
            &[6.0, 20.0, 0.0, 0.0],
            &graph,
        );
        assert_eq!(list.len(), 1);
        let mut c = Crowd::new(graph, GodotRng::new(3));
        c.places = Places::new(list, &c.graph, 21.0);
        for id in 0..6 {
            c.add(id, 1.3, (id % 2) as i32);
        }
        let (mut inside, mut out_again) = (0, 0);
        for _ in 0..60 * 400 {
            c.step(1.0 / 60.0, &[0; 6]);
            inside += (0..6).filter(|&i| pose(&c, i).0 == Pose::Inside).count();
            out_again += c
                .walkers
                .iter()
                .filter(|w| w.visit.is_none() && w.visit_rest > 20.0)
                .count();
        }
        assert!(inside > 0, "nobody went in");
        assert!(out_again > 0, "nobody came out");
    }
}
