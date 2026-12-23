//! Who stops for what: acquaintances meeting on the sidewalk may stop for a chat
//! (sociable and unhurried ones more likely), strollers look into shop windows, now and
//! then someone checks their phone. Never on a crossing, never at the waiting spots
//! of a light, never by the hurried, and only one chat per stretch of sidewalk.

use super::crowd::{Crowd, Graph, State};
use super::crowd_chat::{self, Kind, Phase, Stop};
use super::crowd_dogs;
use super::crowd_places::{Kind as Place, Pose};
use super::crowd_social::{dot, norm, right, sub};
use super::crowd_traits::{self, Tempo};

/// Chance that two acquaintances meeting stop to chat: base plus share of the lower
/// sociability.
const CHAT_BASE: f64 = 0.2;
const CHAT_SOCIAL: f64 = 0.6;
/// Length of a chat (s) before patience shortens it.
const CHAT_TIME: (f64, f64) = (6.0, 25.0);
/// No chat this close (m) to a node with a crossing, nor this close to another chat.
const KERB_CLEAR: f32 = 5.0;
const CHAT_GAP: f32 = 12.0;
/// Stepping aside: how far (m) toward the house side, distance between two chatting.
const ASIDE: f32 = 0.75;
const FACE_GAP: f32 = 1.1;
/// Looking around: how often (s), chance per look for strollers at a shop window and
/// for anybody unhurried at their phone; how long (s).
const LOOK_EVERY: f32 = 2.0;
const WINDOW_CHANCE: f64 = 0.16;
const PHONE_CHANCE: f64 = 0.012;
const LOOK_TIME: (f64, f64) = (3.0, 9.0);
/// After a look, a while (s) of just walking.
const LOOK_REST: (f64, f64) = (30.0, 90.0);
/// A shop window or poster this near (m) catches the eye; houses this near give the side.
const WINDOW_RANGE: f32 = 6.0;
const HOUSE_RANGE: f32 = 16.0;

/// Whether `n` is a node where people wait for a light.
fn kerb(g: &Graph, n: i32) -> bool {
    g.neighbors[n as usize]
        .iter()
        .any(|&m| g.crossing_between(n, m) >= 0)
}

/// Whether person `i` (a leader) walks freely where one may stand aside.
pub fn free_here(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    if w.state != State::Walk || !w.moving || w.parked || w.follow.is_some() {
        return false;
    }
    if w.visit.is_some() || w.stop.is_some() || w.hit.holds() || crowd_dogs::busy(c, i) {
        return false;
    }
    let g = &c.graph;
    if w.current < 0 || w.target < 0 || g.crossing_between(w.current, w.target) >= 0 {
        return false;
    }
    [w.current, w.target].iter().all(|&n| {
        let p = g.nodes[n as usize];
        !kerb(g, n) || dot(sub(p, w.pos), sub(p, w.pos)) > KERB_CLEAR * KERB_CLEAR
    })
}

/// House side of the way at `at` walking along `h`: +1 right, -1 left (nearest building
/// or shop; right without any).
pub fn house_side(c: &Crowd, at: [f32; 2], h: [f32; 2]) -> f32 {
    let r = right(h);
    c.places
        .near(at, HOUSE_RANGE)
        .filter(|&k| {
            !matches!(
                c.places.list[k].kind,
                Place::Bench | Place::Stop | Place::Bin | Place::Poster
            )
        })
        .min_by(|&a, &b| {
            let d = |k: usize| {
                let v = sub(c.places.list[k].spot, at);
                dot(v, v)
            };
            d(a).total_cmp(&d(b))
        })
        .map_or(1.0, |k| {
            if dot(sub(c.places.list[k].spot, at), r) >= 0.0 {
                1.0
            } else {
                -1.0
            }
        })
}

fn stop(kind: Kind, partner: Option<usize>, left: f32, spot: [f32; 2], face: [f32; 2]) -> Stop {
    Stop {
        kind,
        partner,
        phase: Phase::Go,
        left,
        spot,
        face,
        back: [0.0, 0.0],
        pose: if kind == Kind::Look {
            Pose::Look
        } else {
            Pose::Talk
        },
    }
}

fn begin(c: &mut Crowd, i: usize, mut s: Stop) {
    s.back = c.walkers[i].pos;
    c.walkers[i].stop = Some(s);
}

/// Leaders `i` and `j` met head-on and know each other: maybe they stop for a chat.
pub fn chat(c: &mut Crowd, i: usize, j: usize, kind: Kind, time: Option<f32>) -> bool {
    let (ti, tj) = (
        crowd_traits::of(c.walkers[i].id),
        crowd_traits::of(c.walkers[j].id),
    );
    let free = |k: usize| kind == Kind::Dog || free_here(c, k);
    let crowded = kind == Kind::Chat && crowd_chat::near(c, c.walkers[i].pos, CHAT_GAP) > 0;
    if !free(i) || !free(j) || crowded {
        return false;
    }
    if crowd_chat::full(c, c.walkers[i].pos) {
        return false;
    }
    let left = match time {
        Some(t) => t,
        None => {
            if ti.hurried() || tj.hurried() {
                return false;
            }
            let chance = CHAT_BASE + CHAT_SOCIAL * ti.social.min(tj.social) as f64;
            if c.rng.randf() >= chance {
                return false;
            }
            let t = c.rng.randf_range(CHAT_TIME.0, CHAT_TIME.1) as f32;
            (t * (0.6 + 0.4 * ti.patience.min(tj.patience))).max(CHAT_TIME.0 as f32)
        }
    };
    let (pi, pj) = (c.walkers[i].pos, c.walkers[j].pos);
    let along = norm(sub(pj, pi));
    let h = if dot(along, along) > 0.5 {
        along
    } else {
        c.walkers[i].heading
    };
    let mid = [(pi[0] + pj[0]) * 0.5, (pi[1] + pj[1]) * 0.5];
    let r = right(h);
    let side = house_side(c, mid, h);
    let base = [mid[0] + r[0] * side * ASIDE, mid[1] + r[1] * side * ASIDE];
    let half = FACE_GAP * 0.5;
    // Turned a little toward the street, mostly toward each other.
    let tilt = [-r[0] * side * 0.25, -r[1] * side * 0.25];
    let fi = norm([h[0] + tilt[0], h[1] + tilt[1]]);
    let fj = norm([-h[0] + tilt[0], -h[1] + tilt[1]]);
    let si = [base[0] - h[0] * half, base[1] - h[1] * half];
    let sj = [base[0] + h[0] * half, base[1] + h[1] * half];
    begin(c, i, stop(kind, Some(j), left, si, fi));
    begin(c, j, stop(kind, Some(i), left, sj, fj));
    true
}

/// Now and then a free walker stops to look into a shop window or at the phone.
pub fn look(c: &mut Crowd, dt: f32, run: &[bool]) {
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        if !go {
            continue;
        }
        let w = &mut c.walkers[i];
        w.look_rest -= dt;
        if w.look_rest > 0.0 || !free_here(c, i) {
            continue;
        }
        c.walkers[i].look_rest = LOOK_EVERY;
        let t = crowd_traits::of(c.walkers[i].id);
        if t.tempo == Tempo::Hurried {
            continue;
        }
        let (at, h) = (c.walkers[i].pos, c.walkers[i].heading);
        let window = c.places.near(at, WINDOW_RANGE).find(|&k| {
            matches!(
                c.places.list[k].kind,
                Place::Shop | Place::Poster | Place::Food
            )
        });
        let chance = match (window, t.tempo) {
            (Some(_), Tempo::Stroller) => WINDOW_CHANCE,
            (Some(_), _) => WINDOW_CHANCE * 0.25,
            (None, Tempo::Stroller) => PHONE_CHANCE * 1.5,
            (None, _) => PHONE_CHANCE,
        };
        if c.rng.randf() >= chance
            || crowd_chat::near(c, at, KERB_CLEAR) > 0
            || crowd_chat::full(c, at)
        {
            continue;
        }
        let r = right(h);
        let side = house_side(c, at, h);
        let spot = [at[0] + r[0] * side * ASIDE, at[1] + r[1] * side * ASIDE];
        let face = match window {
            Some(k) => norm(sub(c.places.list[k].spot, spot)),
            None => norm([h[0] + r[0] * side * 0.6, h[1] + r[1] * side * 0.6]),
        };
        let left = c.rng.randf_range(LOOK_TIME.0, LOOK_TIME.1) as f32;
        c.walkers[i].look_rest = c.rng.randf_range(LOOK_REST.0, LOOK_REST.1) as f32 + left;
        begin(c, i, stop(Kind::Look, None, left, spot, face));
    }
}

#[cfg(test)]
mod tests {
    use super::super::rng::GodotRng;
    use super::*;

    fn street() -> Crowd {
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
        Crowd::new(graph, GodotRng::new(9))
    }

    /// Two people stopping for a chat step to the same side, face each other, talk and
    /// walk on; the middle of the sidewalk stays free.
    #[test]
    fn a_chat_happens_beside_the_way() {
        let mut c = street();
        c.add(0, 1.4, 1);
        c.add(1, 1.4, 3);
        c.walkers[0].pos = [0.0, 29.0];
        c.walkers[0].heading = [0.0, 1.0];
        c.walkers[1].pos = [0.0, 31.0];
        c.walkers[1].heading = [0.0, -1.0];
        c.walkers[0].current = 1;
        c.walkers[0].target = 2;
        c.walkers[1].current = 3;
        c.walkers[1].target = 2;
        assert!(chat(&mut c, 0, 1, Kind::Chat, Some(5.0)));
        let mut talked = 0;
        for _ in 0..400 {
            c.step(0.05, &[0, 0]);
            let (a, b) = (
                super::super::crowd_visits::pose(&c, 0),
                super::super::crowd_visits::pose(&c, 1),
            );
            if a.0 == Pose::Talk && b.0 == Pose::Talk {
                talked += 1;
                let (p, q) = (c.walkers[0].pos, c.walkers[1].pos);
                assert!(
                    (p[0] - q[0]).abs() < 0.05,
                    "not side by side on the same edge"
                );
                assert!(p[0].abs() > 0.5, "stands in the middle of the way");
                assert!(dot(a.1, b.1) < -0.5, "not facing each other");
            }
        }
        assert!(talked > 60, "talked {talked} steps");
        assert!(
            c.walkers.iter().all(|w| w.stop.is_none()),
            "never walked on"
        );
    }

    #[test]
    fn no_chat_on_a_crossing_or_at_the_kerb() {
        let mut c = street();
        c.graph.crossings.insert((1, 2), 0);
        c.cw.intersection = vec![0];
        c.cw.road_axis = vec![0];
        c.cw.occupants = vec![Default::default()];
        c.add(0, 1.4, 2);
        c.add(1, 1.4, 3);
        c.walkers[0].pos = [0.0, 31.0];
        c.walkers[1].pos = [0.0, 33.0];
        for (i, cur, tgt) in [(0, 2, 3), (1, 3, 2)] {
            c.walkers[i].current = cur;
            c.walkers[i].target = tgt;
            c.walkers[i].state = State::Walk;
            c.walkers[i].moving = true;
        }
        assert!(
            !chat(&mut c, 0, 1, Kind::Chat, Some(5.0)),
            "chatted next to the kerb"
        );
    }
}
