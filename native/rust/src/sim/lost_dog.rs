//! A dog that got away from its owner ([`super::street_events`]): it runs down the
//! sidewalk, waits there and barks at whoever comes near. A player on foot who comes close
//! is followed; led back to the owner it is home again, which the owner rewards
//! ([`super::wishes`]). Nobody helping, it trots back by itself after a while.

use super::crowd::Crowd;
use super::crowd_dogs::{Act as DogAct, BARK_TIME};
use super::crowd_places::Pose;
use super::crowd_react::Act;
use super::crowd_route;
use super::street_events::{Event, dist};
use super::{street_cast as cast, wishes};

#[derive(Clone, Debug, Default)]
pub struct LostDog {
    pub pos: [f32; 2],
    /// Points still to run to, the next one last.
    route: Vec<[f32; 2]>,
    /// Player it follows.
    pub with: Option<String>,
    /// Time (s) until it barks again.
    bark: f32,
    back: bool,
}

impl LostDog {
    /// Where it runs to, or is.
    pub fn bound_for(&self) -> [f32; 2] {
        self.route.first().copied().unwrap_or(self.pos)
    }
}

/// It runs this far (m) at least and most, and this fast (m/s), alone and following.
const AWAY: (f32, f32) = (30.0, 65.0);
const RUN: f32 = 4.2;
const FOLLOW: f32 = 6.0;
/// A player on foot this near (m) is followed, at this distance (m), until this far (m).
const TRUST: f32 = 2.4;
const HEEL: f32 = 1.1;
const LOSE: f32 = 16.0;
/// Back with the owner within this distance (m).
const HOME: f32 = 4.0;
/// It barks at players this near (m) this often (s).
const BARK_NEAR: f32 = 14.0;
const BARK_EVERY: f32 = 3.5;
/// It trots back by itself when this much time (s) is left.
const GIVE_UP: f32 = 40.0;

/// The way for the dog of person `i` to run off; `None` if there is nowhere to go.
pub fn run_off(c: &mut Crowd, i: usize) -> Option<LostDog> {
    let (at, from) = (c.walkers[i].pos, c.walkers[i].target);
    let far: Vec<i32> = (0..c.graph.nodes.len())
        .filter(|&n| (AWAY.0..AWAY.1).contains(&dist(c.graph.nodes[n], at)))
        .map(|n| n as i32)
        .collect();
    if far.is_empty() || from < 0 {
        return None;
    }
    let goal = far[c.rng.randi_range(0, far.len() as i32 - 1) as usize];
    let route = path(c, from, goal)?;
    let pos = c.walkers[i].dog.as_ref()?.pos;
    Some(LostDog {
        pos,
        route,
        ..Default::default()
    })
}

/// Points from node `from` to node `to`, the first one last.
fn path(c: &Crowd, from: i32, to: i32) -> Option<Vec<[f32; 2]>> {
    let mut nodes = crowd_route::find(&c.graph, from, to)?;
    nodes.reverse();
    Some(nodes.iter().map(|&n| c.graph.nodes[n as usize]).collect())
}

fn nearest_node(c: &Crowd, p: [f32; 2]) -> i32 {
    let d = |n: &[f32; 2]| dist(*n, p);
    let nodes = &c.graph.nodes;
    (0..nodes.len())
        .min_by(|&a, &b| d(&nodes[a]).total_cmp(&d(&nodes[b])))
        .map_or(-1, |n| n as i32)
}

/// Moves `p` toward `to` by at most `by` m; true when there.
fn go(p: &mut [f32; 2], to: [f32; 2], by: f32) -> bool {
    let d = dist(*p, to);
    if d <= by {
        *p = to;
        return true;
    }
    *p = [
        p[0] + (to[0] - p[0]) / d * by,
        p[1] + (to[1] - p[1]) / d * by,
    ];
    false
}

/// One step of the dog of event `e`; its owner keeps calling.
pub fn step(c: &mut Crowd, e: &mut Event, dt: f32) {
    let owner = e.cast[0];
    let Some(mut dog) = e.dog.take() else {
        return;
    };
    let look = [dog.pos[0] - e.at[0], dog.pos[1] - e.at[1]];
    let face = (look[0].hypot(look[1]) > 1.0).then(|| super::crowd_social::norm(look));
    cast::show(c, owner, Act::Hail, Pose::Stand, face);
    let near = c.wishes.on_foot(dog.pos, BARK_NEAR);
    if let Some((id, at)) = dog.with.as_ref().and_then(|id| c.wishes.walker(id)) {
        if dist(at, dog.pos) > LOSE {
            dog.with = None;
        } else if dist(at, dog.pos) > HEEL {
            go(&mut dog.pos, at, FOLLOW * dt);
        }
        if dist(dog.pos, e.at) < HOME {
            wishes::dog_home(c, e, &id);
            e.left = 0.0;
        }
    } else {
        dog.with = None;
        alone(c, e, &mut dog, dt);
        if let Some((id, d)) = &near
            && *d < TRUST
        {
            dog.with = Some(id.clone());
            dog.route.clear();
        }
    }
    dog.bark -= dt;
    let barks = near.is_some() && dog.with.is_none() && dog.bark <= 0.0;
    if let Some(d) = c.walkers[owner].dog.as_mut() {
        d.act = DogAct::Loose;
        d.left = f32::INFINITY;
        d.pos = dog.pos;
        d.target = dog.pos;
        if barks {
            d.bark_left = BARK_TIME;
            dog.bark = BARK_EVERY;
        } else {
            d.bark_left = (d.bark_left - dt).max(0.0);
        }
    }
    e.dog = Some(dog);
}

/// Running off, waiting, or trotting back when nobody helps.
fn alone(c: &Crowd, e: &mut Event, dog: &mut LostDog, dt: f32) {
    if let Some(&next) = dog.route.last() {
        if go(&mut dog.pos, next, RUN * dt) {
            dog.route.pop();
        }
        return;
    }
    if dog.back {
        if go(&mut dog.pos, e.at, RUN * dt) {
            e.left = 0.0;
        }
    } else if e.left < GIVE_UP {
        dog.back = true;
        let (a, b) = (nearest_node(c, dog.pos), nearest_node(c, e.at));
        dog.route = path(c, a, b).unwrap_or_default();
    }
}

/// The dog of person `i` is on the leash again.
pub fn home(c: &mut Crowd, i: Option<usize>) {
    if let Some(d) = i.and_then(|i| c.walkers[i].dog.as_mut()) {
        d.act = DogAct::Walk;
        d.left = 0.0;
    }
}
