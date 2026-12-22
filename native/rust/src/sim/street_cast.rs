//! The people of a street event ([`super::street_events`]): somebody walking by takes the
//! part (nobody appears out of nothing), steps to their spot, shows their act there until
//! the event is over and walks on with what they had planned.

use super::crowd::Crowd;
use super::crowd_chat::{Kind as Aside, Phase, Stop};
use super::crowd_meet::{free_here, house_side};
use super::crowd_mood::Role;
use super::crowd_places::Pose;
use super::crowd_react::Act;
use super::crowd_social::right;
use super::street_events::dist;

/// Someone fit for a part is this far (m) from the player, at least and most.
const FROM_PLAYER: (f32, f32) = (25.0, 90.0);
/// Radius of a person against walls (m).
const BODY: f32 = 0.35;
/// Walls this near (m) show the house side of the sidewalk.
const WALL_NEAR: f32 = 6.0;

/// Whether person `i` walks alone and freely, so they can take a part.
pub fn fits(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    w.party == 1 && w.mood.free() && w.react.act == Act::None && free_here(c, i)
}

/// A random person near `who` who fits and whom `want` takes.
pub fn pick(c: &mut Crowd, who: [f32; 2], want: impl Fn(&Crowd, usize) -> bool) -> Option<usize> {
    let list: Vec<usize> = (0..c.walkers.len())
        .filter(|&i| (FROM_PLAYER.0..FROM_PLAYER.1).contains(&dist(c.walkers[i].pos, who)))
        .filter(|&i| fits(c, i) && want(c, i))
        .collect();
    if list.is_empty() {
        return None;
    }
    let k = c.rng.randi_range(0, list.len() as i32 - 1) as usize;
    Some(list[k])
}

/// Spot `out` m beside the way of person `i` (positive toward the houses, negative toward
/// the street) and the direction from the street to the houses.
pub fn beside(c: &Crowd, i: usize, out: f32) -> ([f32; 2], [f32; 2]) {
    let w = &c.walkers[i];
    let r = right(w.heading);
    // The nearest wall says where the houses are; without one the nearest place does.
    let wall = c
        .walls
        .nearest(w.pos, WALL_NEAR)
        .map(|(n, _)| -(n[0] * r[0] + n[1] * r[1]));
    let side = match wall.filter(|d| d.abs() > 0.5) {
        Some(d) => d.signum(),
        None => house_side(c, w.pos, w.heading),
    };
    let house = [r[0] * side, r[1] * side];
    let at = [w.pos[0] + house[0] * out, w.pos[1] + house[1] * out];
    (c.walls.push_out(at, BODY).at, house)
}

/// Person `i` takes a part: walks to `spot`, faces `face` and shows `act` there.
pub fn place(c: &mut Crowd, i: usize, spot: [f32; 2], face: [f32; 2], act: Act) {
    // On the sidewalk, never on the road.
    let spot = c.way.keep_on(&c.graph, c.walls.push_out(spot, BODY).at);
    let w = &mut c.walkers[i];
    w.stop = Some(Stop {
        kind: Aside::Cast,
        partner: None,
        phase: Phase::Go,
        left: f32::INFINITY,
        spot,
        face,
        back: w.pos,
        pose: Pose::Stand,
    });
    w.mood.role = Role::Cast(act);
    w.react = Default::default();
}

/// Person `i` stands in place.
pub fn ready(c: &Crowd, i: usize) -> bool {
    let s = c.walkers[i].stop.as_ref();
    s.is_some_and(|s| s.kind == Aside::Cast && s.phase == Phase::Stay)
}

/// Person `i` still plays their part (not knocked over, moved or gone).
pub fn alive(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    let stop = w.stop.as_ref().is_some_and(|s| s.kind == Aside::Cast);
    stop && matches!(w.mood.role, Role::Cast(_)) && !w.parked && !w.hit.holds()
}

/// Shows `act` toward `face` (or the pose only with [`Act::None`]) once in place.
pub fn show(c: &mut Crowd, i: usize, act: Act, pose: Pose, face: Option<[f32; 2]>) {
    if !ready(c, i) {
        return;
    }
    let w = &mut c.walkers[i];
    let s = w.stop.as_mut().unwrap();
    s.pose = pose;
    if let Some(f) = face {
        s.face = f;
    }
    w.react.act = act;
    w.react.face = s.face;
}

/// The part is over: person `i` steps back onto their way.
pub fn release(c: &mut Crowd, i: usize) {
    let w = &mut c.walkers[i];
    if !matches!(w.mood.role, Role::Cast(_)) {
        return;
    }
    w.mood.role = Role::None;
    w.react.act = Act::None;
    if let Some(s) = w.stop.as_mut().filter(|s| s.kind == Aside::Cast) {
        s.phase = Phase::Back;
        s.left = 0.0;
    }
}
