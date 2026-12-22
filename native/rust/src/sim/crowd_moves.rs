//! What people do to each other besides making room ([`super::crowd_social`]): personal
//! space while standing, stumbling when the player bumps into them, greeting in passing.

use super::crowd::{Crowd, State};
use super::crowd_social::{
    BUMP_RANGE, BUMP_SPEED, GREET_CHANCE, GREET_PAUSE, GREET_TIME, RETURN_RATE, SPREAD_MAX,
    SPREAD_RATE, STUMBLE_DAMP, STUMBLE_PUSH, STUMBLE_TIME, Seen, dot, move_toward, norm, right,
    sub,
};

/// Personal space on an open sidewalk and where it is busy (m).
pub const ROOM_OPEN: f32 = 0.85;
pub const ROOM_TIGHT: f32 = 0.5;
/// Others within this radius (m) count towards how busy it is: from `BUSY_FROM`
/// on the space shrinks, at `BUSY_FULL` it is tight.
const BUSY_RADIUS: f32 = 3.0;
const BUSY_FROM: f32 = 2.0;
const BUSY_FULL: f32 = 7.0;
/// Room times this counts as clear again; share of overlap to parting speed.
const CLEAR: f32 = 1.2;
const PART_GAIN: f32 = 4.0;

/// Greeting between `i` and `j`, rolled once per encounter.
pub(crate) fn greet(c: &mut Crowd, i: usize, j: usize, seen: &[Seen]) {
    let (id_i, id_j) = (c.walkers[i].id, c.walkers[j].id);
    if c.walkers[i].soc.last_met == id_j {
        return;
    }
    let lead_j0 = c.walkers[j].follow.map_or(j, |(l, _)| l);
    if c.walkers[i].soc.greet_pause > 0.0 || c.walkers[lead_j0].soc.greet_pause > 0.0 {
        return;
    }
    c.walkers[i].soc.last_met = id_j;
    let lead_j = c.walkers[j].follow.map_or(j, |(l, _)| l);
    c.walkers[lead_j].soc.last_met = id_i;
    // Acquaintances always greet (and may stop for a chat); strangers rarely nod.
    let known = super::crowd_traits::know(id_i, c.walkers[lead_j].id);
    if !known && c.rng.randf() >= GREET_CHANCE {
        return;
    }
    let to_j = norm(sub(seen[j].at, seen[i].at));
    let w = &mut c.walkers[i].soc;
    w.greet_left = GREET_TIME;
    w.greet_dir = to_j;
    w.greet_pause = GREET_PAUSE;
    let v = &mut c.walkers[j].soc;
    v.greet_left = GREET_TIME;
    v.greet_dir = [-to_j[0], -to_j[1]];
    v.greet_pause = GREET_PAUSE;
    if known {
        super::crowd_meet::chat(c, i, lead_j, super::crowd_chat::Kind::Chat, None);
    }
}

/// Personal space of `i`: wide on an open sidewalk, tight where many people are
/// (corners, busy streets) and while waiting at or crossing at a light.
pub(crate) fn room(c: &Crowd, i: usize, seen: &[Seen], near: &[usize]) -> f32 {
    if matches!(c.walkers[i].state, State::Wait | State::Cross) {
        return ROOM_TIGHT;
    }
    let me = seen[i].at;
    let around = near
        .iter()
        .filter(|&&j| {
            let d = sub(me, seen[j].at);
            j != i && dot(d, d) < BUSY_RADIUS * BUSY_RADIUS
        })
        .count() as f32;
    let busy = ((around - BUSY_FROM) / (BUSY_FULL - BUSY_FROM)).clamp(0.0, 1.0);
    ROOM_OPEN + (ROOM_TIGHT - ROOM_OPEN) * busy
}

/// Standing people and companions keep their personal space (the one ranked lower moves
/// when two stand on the same spot); walking on, the offset goes back to the path.
pub(crate) fn spread(c: &mut Crowd, i: usize, dt: f32, seen: &[Seen], near: &[usize]) {
    let me = seen[i];
    let personal = room(c, i, seen, near);
    c.walkers[i].soc.busy = (ROOM_OPEN - personal) / (ROOM_OPEN - ROOM_TIGHT);
    let crowded = near.iter().any(|&j| {
        let d = sub(me.at, seen[j].at);
        j != i && dot(d, d) < personal * personal
    });
    // Between "too close" and "far enough" the offset rests, so it does not flutter.
    let clear = !near.iter().any(|&j| {
        let d = sub(me.at, seen[j].at);
        j != i && dot(d, d) < (personal * CLEAR) * (personal * CLEAR)
    });
    let s = &mut c.walkers[i].soc;
    if me.moving && !me.leader && !crowded && !clear {
        return;
    }
    if me.moving && (me.leader || !crowded) {
        let l = dot(s.spread, s.spread).sqrt();
        let k = if l > 1e-4 {
            move_toward(l, 0.0, SPREAD_RATE * 0.5 * dt) / l
        } else {
            0.0
        };
        s.spread = [s.spread[0] * k, s.spread[1] * k];
        return;
    }
    let mut push = [0.0f32, 0.0];
    for &j in near {
        if j == i {
            continue;
        }
        let rel = sub(me.at, seen[j].at);
        let d = dot(rel, rel).sqrt();
        if d >= personal {
            continue;
        }
        let dir = if d > 1e-3 {
            [rel[0] / d, rel[1] / d]
        } else if me.rank < seen[j].rank {
            right(me.head)
        } else {
            continue;
        };
        let k = (personal - d) / personal;
        push = [push[0] + dir[0] * k, push[1] + dir[1] * k];
    }
    // The deeper they stand in each other's space the faster they part: no overshooting.
    let dir = norm(push);
    let ease = (dot(push, push).sqrt() * PART_GAIN).min(1.0);
    let step = [dir[0] * ease, dir[1] * ease];
    let mut next = [
        s.spread[0] + step[0] * SPREAD_RATE * dt,
        s.spread[1] + step[1] * SPREAD_RATE * dt,
    ];
    let l = dot(next, next).sqrt();
    if l > SPREAD_MAX {
        next = [next[0] / l * SPREAD_MAX, next[1] / l * SPREAD_MAX];
    }
    s.spread = next;
}

/// Player bump and the stumble afterwards: pushed aside, then back to the path.
pub(crate) fn stumble(
    c: &mut Crowd,
    i: usize,
    dt: f32,
    me: &Seen,
    bumpers: &[([f32; 2], [f32; 2])],
) {
    let s = &mut c.walkers[i].soc;
    s.greet_left = (s.greet_left - dt).max(0.0);
    s.greet_pause = (s.greet_pause - dt).max(0.0);
    if s.stumble_left <= 0.0 {
        for &(at, v) in bumpers {
            let rel = sub(me.at, at);
            let speed = dot(v, v).sqrt();
            if dot(rel, rel).sqrt() < BUMP_RANGE && speed > BUMP_SPEED {
                let away = norm([rel[0] + v[0] / speed * 0.5, rel[1] + v[1] / speed * 0.5]);
                let push = STUMBLE_PUSH + 0.3 * speed;
                s.stumble_vel = [away[0] * push, away[1] * push];
                s.stumble_left = STUMBLE_TIME;
                s.greet_left = 0.0;
                break;
            }
        }
    }
    if s.stumble_left > 0.0 {
        s.stumble_left = (s.stumble_left - dt).max(0.0);
        s.stumble_off[0] += s.stumble_vel[0] * dt;
        s.stumble_off[1] += s.stumble_vel[1] * dt;
        let damp = libm::expf(-STUMBLE_DAMP * dt);
        s.stumble_vel = [s.stumble_vel[0] * damp, s.stumble_vel[1] * damp];
    } else {
        let l = dot(s.stumble_off, s.stumble_off).sqrt();
        let k = if l > 1e-4 {
            move_toward(l, 0.0, RETURN_RATE * dt) / l
        } else {
            0.0
        };
        s.stumble_off = [s.stumble_off[0] * k, s.stumble_off[1] * k];
    }
}

#[cfg(test)]
mod tests {
    use super::super::crowd_social::{offset, right};
    use super::*;

    use super::super::crowd::Graph;
    use super::super::rng::GodotRng;

    /// Two people on one line walk toward each other: both keep right and pass without
    /// touching, and nobody stands still for long.
    #[test]
    fn oncoming_people_pass_each_other() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [0.0, 30.0]],
            neighbors: vec![vec![1], vec![0]],
            crossings: Default::default(),
            sidewalk_y: 0.0,
        };
        let mut c = Crowd::new(graph, GodotRng::new(7));
        c.add(0, 1.4, 0);
        c.add(1, 1.4, 1);
        let mut closest = f32::MAX;
        let mut waited = 0;
        for _ in 0..600 {
            c.step(1.0 / 60.0, &[0, 0]);
            let (a, b) = (offset(&c, 0), offset(&c, 1));
            let pa = [c.walkers[0].pos[0] + a[0], c.walkers[0].pos[1] + a[1]];
            let pb = [c.walkers[1].pos[0] + b[0], c.walkers[1].pos[1] + b[1]];
            let d = sub(pa, pb);
            closest = closest.min(dot(d, d).sqrt());
            waited += (c.walkers[0].soc.pace == 0.0) as i32 + (c.walkers[1].soc.pace == 0.0) as i32;
        }
        assert!(closest > ROOM_TIGHT * 0.8, "closest {closest}");
        assert!(waited < 60, "waited {waited} steps");
    }

    #[test]
    fn right_of_walking_direction() {
        assert_eq!(right([0.0, 1.0]), [-1.0, 0.0]);
        assert_eq!(right([1.0, 0.0]), [-0.0, 1.0]);
    }
}
