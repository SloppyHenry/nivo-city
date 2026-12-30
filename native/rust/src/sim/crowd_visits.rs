//! Stopping by: a person walking past a place may step off their path to it, stay a
//! while (inside, seated, standing) and then return to where they left the path.
//! At a counter (snack bar, kiosk) they queue one behind the other, order, and then eat
//! standing face to face in little groups, sit on a bench nearby or walk on.

use std::collections::HashMap;

use super::crowd::{Crowd, Graph, State, Walker};
use super::crowd_crowding::damp_at;
use super::crowd_dogs;
use super::crowd_doorstep;
use super::crowd_near::NodeGrid;
use super::crowd_night;
use super::crowd_places::{Kind, Place, Places, Pose, classify, rule};
use super::crowd_routine;
use super::crowd_venue;
use super::nightlife;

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
    pub stage: Stage,
    /// Time (s) at the front of the queue until served.
    pub order: f32,
    /// Pose and facing while staying (counter guests after ordering).
    pub pose: Pose,
    pub face: [f32; 2],
    /// Bench or table booked to eat at, and standing spot taken (bit index).
    pub seat: Option<usize>,
    pub slot: Option<u8>,
    /// Index of the visitor (for the queue).
    pub me: usize,
}

/// Steps of a counter visit; other places only know `Plain`.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Stage {
    Plain,
    Line,
    Eat,
}

/// Queue: gap (m) between people, how many stand in line at most, serving time (s).
const LINE_GAP: f32 = 0.75;
pub(super) const LINE_MAX: usize = 5;
const ORDER: (f32, f32) = (4.0, 9.0);
/// Standing spots around a counter: pairs (two bits each) facing each other.
const HANG_PAIRS: u8 = 3;
/// Distance between people standing at a counter (m).
const COUNTER_GAP: f32 = 1.1;
/// Benches and tables this near (m) a counter are used to eat at.
const SEAT_RANGE: f32 = 16.0;

/// Places from model names and `x, z, facing x, facing z` per model; models of no
/// [`Kind`] are skipped. Visitors stand on the sidewalk side of the place.
pub fn places(models: &[String], data: &[f32], graph: &Graph) -> Vec<Place> {
    let near = NodeGrid::new(&graph.nodes);
    let mut kinds: HashMap<&str, Option<Kind>> = HashMap::new();
    let mut out = Vec::new();
    for (k, m) in models.iter().enumerate() {
        let (Some(kind), Some(d)) = (
            *kinds.entry(m).or_insert_with(|| classify(m)),
            data.get(k * 4..k * 4 + 4),
        ) else {
            continue;
        };
        let pos = [d[0], d[1]];
        let Some(ni) = near.nearest(pos) else {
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
        let front = (d[2] * d[2] + d[3] * d[3]).sqrt();
        let (spot, face) = match (kind, rule(kind).pose) {
            // Buildings know their entrance (just outside the facade): go there, not
            // straight at the middle of the building and into its wall.
            (_, Pose::Inside) if front >= 0.5 => (
                [pos[0] + d[2], pos[1] + d[3]],
                [-d[2] / front, -d[3] / front],
            ),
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
            line: Vec::new(),
            hang: 0,
            queue: nightlife::queue(m, pos, [d[2], d[3]]),
        });
        if matches!(kind, Kind::Building | Kind::Home) {
            out.extend(crowd_doorstep::make(pos, [d[2], d[3]], &near, graph));
        }
        if matches!(kind, Kind::Bar | Kind::Club) && front >= 0.5 {
            out.extend(crowd_venue::doors(m, &out[out.len() - 1]));
        }
    }
    out
}

/// Walking people who are free now and then look around and may stop by a place.
pub fn decide(c: &mut Crowd, dt: f32, run: &[bool]) {
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        let w = &c.walkers[i];
        if !go || w.follow.is_some() || w.visit.is_some() || w.state != State::Walk || !w.moving {
            continue;
        }
        if crowd_dogs::busy(c, i) || crowd_routine::on_plan(c, i) || w.stop.is_some() {
            continue;
        }
        // Hurried people never drop in; strollers do more often than others.
        let mood = match super::crowd_traits::of(c.walkers[i].id).tempo {
            super::crowd_traits::Tempo::Hurried => continue,
            super::crowd_traits::Tempo::Normal => 0.8,
            super::crowd_traits::Tempo::Stroller => 1.6,
        };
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
                (p.kind != Kind::PubDoor || crowd_night::room(c, k, c.walkers[i].party))
                    && c.places.room(k)
                    && !p.queue_full()
                    && !super::crowd_chat::full(c, p.spot)
                    && d[0] * d[0] + d[1] * d[1] <= reach * reach
                    && !c
                        .places
                        .roads
                        .blocked(at, p.spot, c.walkers[i].ground_y as f32)
            })
            // Crowded spots draw less, so a few benches don't gather everybody.
            .map(|k| {
                (
                    k,
                    c.places.weight(k) * damp_at(&c.crowding, c.places.list[k].spot),
                )
            })
            .filter(|&(_, wt)| wt > 0.0)
            .collect();
        let total: f32 = options.iter().map(|o| o.1).sum();
        if total <= 0.0 || c.rng.randf() as f32 >= 1.0 - libm::expf(-total * CHANCE * mood) {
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
        book(c, i, k, false);
    }
}

/// Person `i` steps off toward place `k`; false (nothing booked) if it is full.
/// `force`: home and work always take them in.
pub(super) fn book(c: &mut Crowd, i: usize, k: usize, force: bool) -> bool {
    let r = rule(c.places.list[k].kind);
    let p = &c.places.list[k];
    let full = p.users >= r.cap || p.queue_full();
    if full && !force {
        return false;
    }
    let w = &c.walkers[i];
    if c.places.roads.blocked(w.pos, p.spot, w.ground_y as f32) {
        return false; // never straight over a road, not even home
    }
    let left = c.rng.randf_range(r.stay.0 as f64, r.stay.1 as f64) as f32;
    let rest_after = c.rng.randf_range(REST.0 as f64, REST.1 as f64) as f32;
    let p = &mut c.places.list[k];
    let seated = r.pose != Pose::Inside && !p.counter();
    let bit = seated.then(|| take_seat(p)).flatten();
    if seated && bit.is_none() && !force {
        return false; // every seat and spot taken: nobody sits on anybody's lap
    }
    // Everybody uses the same door; only seats and standing spots lie side by side.
    let spot = if r.pose == Pose::Inside {
        p.spot
    } else {
        seat_spot(p, bit.unwrap_or(p.users))
    };
    p.users += 1;
    let queue = p.queue_max() > 0;
    if queue {
        p.line.push(i);
    }
    let face = p.face;
    let mut order = c.rng.randf_range(ORDER.0 as f64, ORDER.1 as f64) as f32;
    if c.places.list[k].kind == Kind::Club {
        order *= crowd_venue::DOORMAN;
    }
    let w = &mut c.walkers[i];
    w.visit = Some(Visit {
        place: k,
        phase: Phase::Go,
        left,
        rest_after,
        back: w.pos,
        spot,
        stage: if queue { Stage::Line } else { Stage::Plain },
        order,
        pose: r.pose,
        face,
        seat: None,
        slot: bit,
        me: i,
    });
    if let (Kind::Doorstep, Some(b)) = (c.places.list[k].kind, bit) {
        crowd_doorstep::arrange(c, i, k, b);
    }
    if let (Kind::PubDoor, Some(b)) = (c.places.list[k].kind, bit) {
        let (spot, face) = crowd_night::in_ring(&c.places.list[k], b);
        if let Some(v) = c.walkers[i].visit.as_mut() {
            (v.spot, v.face) = (spot, face);
        }
    }
    true
}

/// Takes person `i` out of the queue at its place (they stand at the plain spot).
pub(super) fn leave_line(c: &mut Crowd, i: usize) {
    if let Some(v) = c.walkers[i].visit.as_mut()
        && v.stage == Stage::Line
    {
        c.places.list[v.place].line.retain(|&j| j != i);
        v.stage = Stage::Plain;
    }
}

/// First free seat of `p` (taken now), if its spots are counted in bits.
fn take_seat(p: &mut Place) -> Option<u8> {
    let cap = rule(p.kind).cap.min(16);
    let b = (0..cap).find(|&b| p.hang & (1 << b) == 0)?;
    p.hang |= 1 << b;
    Some(b)
}

/// Seat or standing spot `n` side by side at `p`.
fn seat_spot(p: &Place, n: u8) -> [f32; 2] {
    let r = rule(p.kind);
    let n = n as f32 - (r.cap as f32 - 1.0) * 0.5;
    // At a counter the ones who have ordered stand apart, not in one tight row.
    let gap = match (r.pose, p.counter()) {
        (Pose::Sit, _) => 0.5,
        (_, true) => COUNTER_GAP,
        _ => 0.4,
    };
    let s = side(p.face);
    [p.spot[0] + s[0] * n * gap, p.spot[1] + s[1] * n * gap]
}

/// Side of a place (to the right when facing it).
fn side(face: [f32; 2]) -> [f32; 2] {
    [face[1], -face[0]]
}

/// Spot `j` in the queue of `p`: along the front, slightly fanning out to the street.
fn line_spot(p: &Place, j: usize) -> [f32; 2] {
    if p.kind == Kind::Club {
        return crowd_venue::line_spot(p, j);
    }
    let (s, f, j) = (side(p.face), p.face, j as f32);
    [
        p.spot[0] + s[0] * j * LINE_GAP - f[0] * j * 0.25,
        p.spot[1] + s[1] * j * LINE_GAP - f[1] * j * 0.25,
    ]
}

/// Standing spot `b` near a counter (other side than the queue) and its facing: the two
/// of a pair look at each other.
fn hang_spot(p: &Place, b: u8) -> ([f32; 2], [f32; 2]) {
    let (s, f) = (side(p.face), p.face);
    let pair = (b / 2) as f32;
    let along = -1.6 - pair * 1.5;
    let out = 1.4 + (pair % 2.0) * 0.6;
    let c = [
        p.spot[0] + s[0] * along - f[0] * out,
        p.spot[1] + s[1] * along - f[1] * out,
    ];
    let sign = if b.is_multiple_of(2) { -1.0 } else { 1.0 };
    let half = 0.42;
    let at = [c[0] + s[0] * sign * half, c[1] + s[1] * sign * half];
    // Turned a bit toward the counter, mostly toward the partner.
    let look = [-s[0] * sign + f[0] * 0.3, -s[1] * sign + f[1] * 0.3];
    let l = (look[0] * look[0] + look[1] * look[1]).sqrt();
    (at, [look[0] / l, look[1] / l])
}

/// Mixes a person and a place into a number 0..100 (no rng in the walk step).
fn roll(w: &Walker, k: usize) -> u64 {
    ((w.id as u64).wrapping_mul(2_654_435_761) ^ (k as u64).wrapping_mul(40_503)) % 100
}

/// Served at the counter: pick where to eat (free bench, next to someone standing,
/// a fresh standing spot) or just walk on with it.
fn served(w: &mut Walker, v: &mut Visit, places: &mut Places) {
    let k = v.place;
    let me = v.me;
    places.list[k].line.retain(|&j| j != me);
    v.stage = Stage::Eat;
    v.phase = Phase::Go;
    let r = roll(w, k);
    let at = places.list[k].spot;
    if r < 35 {
        let seat = places
            .near(at, SEAT_RANGE)
            .filter(|&s| {
                let p = &places.list[s];
                matches!(p.kind, Kind::Bench | Kind::Table)
                    && p.users < rule(p.kind).cap
                    && !places.roads.blocked(w.pos, p.spot, w.ground_y as f32)
            })
            .min_by(|&a, &b| {
                let d = |s: usize| {
                    let q = places.list[s].spot;
                    (q[0] - at[0]).powi(2) + (q[1] - at[1]).powi(2)
                };
                d(a).total_cmp(&d(b))
            });
        if let Some(s) = seat {
            let p = &mut places.list[s];
            if let Some(b) = take_seat(p) {
                v.spot = seat_spot(p, b);
                v.face = p.face;
                v.pose = Pose::Sit;
                v.seat = Some(s);
                v.slot = Some(b);
                p.users += 1;
                return;
            }
        }
    }
    if r < 85 {
        let p = &mut places.list[k];
        // Join someone standing alone first, so people talk to each other.
        let free = (0..HANG_PAIRS * 2).filter(|&b| p.hang & (1 << b) == 0);
        let partnered = free.clone().find(|&b| p.hang & (1 << (b ^ 1)) != 0);
        if let Some(b) = partnered
            .or_else(|| free.clone().nth((r as usize) % 2))
            .or_else(|| free.clone().next())
        {
            p.hang |= 1 << b;
            let (spot, face) = hang_spot(p, b);
            v.spot = spot;
            v.face = face;
            v.pose = if (r + b as u64).is_multiple_of(2) {
                Pose::Talk
            } else {
                Pose::Eat
            };
            v.slot = Some(b);
            return;
        }
    }
    // Takes it along.
    v.left = 0.0;
    v.phase = Phase::Back;
}

/// One step of a person on a visit (instead of walking the path).
pub fn walk(w: &mut Walker, delta: f64, places: &mut Places, graph: &Graph) {
    let Some(mut v) = w.visit.take() else {
        return;
    };
    let dt = delta as f32;
    let speed = (w.speed * w.soc.pace * w.mood.rush) as f32 * dt;
    if v.stage == Stage::Line {
        queue(w, &mut v, dt, speed, places);
        w.visit = Some(v);
        return;
    }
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
                w.heading = v.face;
            }
        }
        Phase::Stay => {
            w.moving = false;
            v.left -= dt;
            if v.left <= 0.0 {
                free_spots(&mut v, places);
                v.phase = Phase::Back;
            }
        }
    }
    w.visit = Some(v);
}

/// In the queue: walk up to one's place in line, wait, move up, get served at the front.
fn queue(w: &mut Walker, v: &mut Visit, dt: f32, speed: f32, places: &mut Places) {
    let p = &places.list[v.place];
    let j = p
        .line
        .iter()
        .position(|&x| x == v.me)
        .unwrap_or(p.line.len());
    let to = line_spot(p, j);
    let face = if j == 0 {
        p.face
    } else {
        let a = line_spot(p, j - 1);
        let d = [a[0] - to[0], a[1] - to[1]];
        let l = (d[0] * d[0] + d[1] * d[1]).sqrt().max(1e-3);
        [d[0] / l, d[1] / l]
    };
    // Shuffle up at a slow pace, not a sprint.
    let pace = if v.phase == Phase::Go {
        speed
    } else {
        speed * 0.6
    };
    if step(w, to, pace) {
        w.moving = false;
        w.heading = face;
        v.phase = Phase::Stay;
        if j == 0 {
            v.order -= dt;
            if v.order <= 0.0 && places.list[v.place].kind == Kind::Club {
                crowd_venue::let_in(v, &mut places.list[v.place]);
            } else if v.order <= 0.0 {
                served(w, v, places);
            }
        }
    }
}

/// Gives back a booked bench seat or standing spot.
fn free_spots(v: &mut Visit, places: &mut Places) {
    let at = v.seat.take();
    if let Some(s) = at {
        let p = &mut places.list[s];
        p.users = p.users.saturating_sub(1);
    }
    if let Some(b) = v.slot.take() {
        places.list[at.unwrap_or(v.place)].hang &= !(1 << b);
    }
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
    if c.walkers[i].mood.rides() {
        return (Pose::Inside, [0.0, 1.0]);
    }
    if let Some(p) = super::crowd_chat::pose(c, i) {
        return p;
    }
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    let Some(v) = c.walkers[lead]
        .visit
        .as_ref()
        .filter(|v| v.phase == Phase::Stay)
    else {
        return (Pose::None, [0.0, 1.0]);
    };
    let (pose, face) = match v.stage {
        Stage::Line => (Pose::Stand, c.walkers[lead].heading),
        _ => (v.pose, v.face),
    };
    let pose = if lead != i && pose != Pose::Inside {
        Pose::Stand
    } else {
        pose
    };
    (pose, face)
}

/// Whether `i` (or its leader) is inside a building and stays there longer than `soon` s.
pub fn indoors(c: &Crowd, i: usize, soon: f32) -> bool {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    c.walkers[lead]
        .visit
        .as_ref()
        .is_some_and(|v| v.phase == Phase::Stay && v.pose == Pose::Inside && v.left > soon)
}

/// Whether `i` (or its leader) is at a place right now; they keep still.
pub fn staying(c: &Crowd, i: usize) -> bool {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    c.walkers[lead]
        .visit
        .as_ref()
        .is_some_and(|v| v.phase == Phase::Stay)
}

/// Ends the stay of person `i` now: out of the queue, spots given back, walking back.
pub(super) fn leave(c: &mut Crowd, i: usize) {
    leave_line(c, i);
    if let Some(mut v) = c.walkers[i].visit.take() {
        free_spots(&mut v, &mut c.places);
        v.phase = Phase::Back;
        c.walkers[i].visit = Some(v);
    }
}

/// Frees the place of a person who is moved or regrouped mid-visit.
pub fn cancel(c: &mut Crowd, i: usize) {
    if let Some(mut v) = c.walkers[i].visit.take() {
        free_spots(&mut v, &mut c.places);
        let p = &mut c.places.list[v.place];
        p.users = p.users.saturating_sub(1);
        p.line.retain(|&j| j != i);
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

    /// At a snack bar people queue in a line, then eat standing in pairs or on the bench
    /// nearby; nobody stands on top of anybody else.
    #[test]
    fn snack_bar_has_a_queue_and_eaters() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [0.0, 40.0]],
            neighbors: vec![vec![1], vec![0]],
            crossings: Default::default(),
            sidewalk_y: 0.0,
        };
        let list = places(
            &[
                "pommesbude/pommesbude_aussen".to_string(),
                "parkbank".to_string(),
            ],
            &[5.0, 20.0, 0.0, 0.0, 3.0, 26.0, -1.0, 0.0],
            &graph,
        );
        let mut c = Crowd::new(graph, GodotRng::new(5));
        c.places = Places::new(list, &c.graph, 19.0);
        let n = 24;
        for id in 0..n {
            c.add(id, 1.3, (id % 2) as i32);
        }
        let levels = vec![0; n as usize];
        let (mut queued, mut sat, mut paired, mut overlap) = (0, 0, 0, 0);
        for _ in 0..60 * 300 {
            c.step(1.0 / 60.0, &levels);
            queued = queued.max(c.places.list[0].line.len());
            let still: Vec<&Walker> = c
                .walkers
                .iter()
                .filter(|w| w.visit.as_ref().is_some_and(|v| v.phase == Phase::Stay))
                .collect();
            for w in &still {
                let v = w.visit.as_ref().unwrap();
                sat += (v.pose == Pose::Sit && v.stage == Stage::Eat) as usize;
                paired += (v.slot.is_some()) as usize;
            }
            for a in 0..still.len() {
                for b in a + 1..still.len() {
                    let (p, q) = (still[a].pos, still[b].pos);
                    if (p[0] - q[0]).powi(2) + (p[1] - q[1]).powi(2) < 0.3 * 0.3 {
                        overlap += 1;
                    }
                }
            }
        }
        assert!(queued >= 2, "no queue formed ({queued})");
        assert!(sat > 0, "nobody sat on the bench");
        assert!(paired > 0, "nobody stood around eating");
        assert_eq!(overlap, 0, "people stood on top of each other");
    }
}
