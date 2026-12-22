//! How a person gets out of the way ([`super::crowd_hit`]): several ways to jump, so a
//! street full of people never moves in step. Which one depends on the time left, the
//! person and how often they had to jump already. The codes also carry the frightened face
//! on the display (`CitizenReact`), for guests too.

use super::crowd::Graph;
use super::crowd_hit::{BODY, Car, Hit, REACH, chance};
use super::crowd_way::Walkway;
use super::walls::Walls;

/// Reaction codes, after those of [`super::crowd_react::Act`].
pub const SCARED: u8 = 8;
pub const HOP: u8 = 9;
pub const BACK: u8 = 10;
pub const ROLL: u8 = 11;
pub const RUN: u8 = 12;
/// Pushed or punched by someone ([`super::crowd_fight`]).
pub const STAGGER: u8 = 13;

/// One way of moving out of the way.
#[derive(Clone, Copy, Debug)]
pub struct Way {
    /// Duration (s), height (m), number of small hops in it, extra metres to the side.
    pub time: f32,
    pub height: f32,
    pub hops: f32,
    pub far: f32,
    /// Standing there afterwards (s).
    pub breath: f32,
    /// Keeps facing the danger instead of turning to where they go.
    pub faces: bool,
}

/// Shape of style `code`.
pub fn way(code: u8) -> Way {
    let w = |time, height, hops, far, breath, faces| Way {
        time,
        height,
        hops,
        far,
        breath,
        faces,
    };
    match code {
        BACK => w(0.5, 0.14, 2.0, 0.2, 1.4, true),
        ROLL => w(0.62, 0.32, 1.0, 0.9, 1.3, false),
        RUN => w(0.7, 0.06, 3.0, 1.1, 0.8, false),
        STAGGER => w(0.45, 0.05, 2.0, 0.0, 0.7, true),
        _ => w(0.38, 0.45, 1.0, 0.0, 1.1, true),
    }
}

/// A style for person `id` jumping for the `n`-th time with `left` seconds until the car
/// is there: only the quick ones if there is hardly any time.
pub fn pick(id: i64, n: u8, left: f32) -> u8 {
    let u = chance(id, 40 + n as u64);
    if left < 0.45 {
        return if u < 0.6 { HOP } else { ROLL };
    }
    match u {
        u if u < 0.3 => HOP,
        u if u < 0.55 => BACK,
        u if u < 0.75 => ROLL,
        _ => RUN,
    }
}

/// Where person `id` jumps from `p`: `out` metres to the side of the car (signed), at a
/// slant that differs from person to person, a little along the car's way or against it.
pub fn target(id: i64, n: u8, p: [f32; 2], f: [f32; 2], out: f32) -> [f32; 2] {
    let slant = (chance(id, 60 + n as u64) - 0.5) * 1.1 * out.abs();
    [
        p[0] + f[1] * out + f[0] * slant,
        p[1] - f[0] * out + f[1] * slant,
    ]
}

/// A jump that would end on the roadway ends on the sidewalk instead, if that is out of the
/// car's way too.
pub fn keep(h: &mut Hit, way: &Walkway, graph: &Graph, car: &Car, walls: &Walls) {
    let kept = way.keep_on(graph, h.to);
    let rel = [kept[0] - car.at[0], kept[1] - car.at[1]];
    let lat = rel[0] * car.yaw.cos() - rel[1] * car.yaw.sin();
    if lat.abs() > REACH[0] + 0.2 && walls.reach(h.at, kept, BODY) > 0.99 {
        h.to = kept;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_crowd_does_not_jump_in_step() {
        let mut seen = [0; 16];
        for id in 0..200 {
            seen[pick(id, 0, 1.0) as usize] += 1;
        }
        for code in [HOP, BACK, ROLL, RUN] {
            assert!(seen[code as usize] > 20, "style {code}: {seen:?}");
        }
    }

    #[test]
    fn the_same_person_varies() {
        let varied = (0..100)
            .filter(|&id| (1..4).any(|n| pick(id, n, 1.0) != pick(id, 0, 1.0)))
            .count();
        assert!(varied > 80, "{varied}");
    }

    #[test]
    fn directions_spread_but_lead_out_of_the_way() {
        let (mut lo, mut hi) = (f32::MAX, f32::MIN);
        for id in 0..100 {
            let t = target(id, 0, [0.0, 0.0], [0.0, 1.0], 2.0);
            assert!((t[0] - 2.0).abs() < 1e-5, "always aside: {t:?}");
            (lo, hi) = (lo.min(t[1]), hi.max(t[1]));
        }
        assert!(hi - lo > 1.5, "{lo}..{hi}");
    }
}
