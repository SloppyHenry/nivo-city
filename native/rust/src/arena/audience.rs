//! The audience: places on the floor and in the stands, the order in which they fill, and
//! which of the people are shown as full figures. Places are in the hall's own space, Godot
//! axes: the stage lies at +z, the foyer at -z, 0 = middle of the floor.

use crate::sim::night_stands::{chance, mix};

/// Looks (faces, clothes) in the audience; the game hands over one color of clothes for each.
pub const LOOKS: u64 = 48;
/// Numbers per instance: transform (3 rows of 4), color, custom data.
pub const PER_FAR: usize = 20;

/// The floor: half width, front (foyer side) and stage edge, radius of the front corners (m).
const HALF: f32 = 17.3;
const FRONT: f32 = -17.3;
const EDGE: f32 = 19.8;
const CORNER: f32 = 7.3;
/// Kept free (x from the middle, z from, z to): catwalk, stage at its end, desks with their
/// ramp, ways in from the two tunnels.
const FREE: [[f32; 4]; 5] = [
    [0.0, 2.6, 9.4, 21.0],
    [0.0, 4.6, 4.4, 10.6],
    [0.0, 5.8, -13.2, -3.7],
    [0.0, 5.8, -16.0, -13.2],
    [2.6, 9.4, -17.3, -14.5],
];
/// Distance between two people standing (m), and how far each is off the grid.
const STEP: f32 = 0.85;
const LOOSE: f32 = 0.2;
/// The floor fills first: seats come this much later in the order (share of the whole).
const SEATS_LATER: f32 = 0.35;
/// Middle of the stage: where everybody looks.
const STAGE_Z: f32 = 24.0;
/// Full figures within this distance of the camera (m); one shown already may be this much
/// further away than another before they swap.
pub const NEAR_M: f32 = 13.0;
const KEEP_M: f32 = 2.0;
/// A cushion belongs to a seat this close, and is less than this above its floor (m).
const SAME_SEAT: f32 = 0.2;
const SAME_FLOOR: f32 = 1.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    pub pos: [f32; 3],
    /// Radians about y, 0 looks to -z.
    pub yaw: f32,
    pub sits: bool,
}

pub struct Audience {
    /// In the order in which they fill.
    pub places: Vec<Place>,
    /// Places players have.
    away: Vec<usize>,
    seed: u64,
    evening: i64,
}

/// Whether somebody can stand at `x`, `z` on the floor.
pub fn on_floor(x: f32, z: f32) -> bool {
    let ax = x.abs();
    if ax > HALF || !(FRONT..=EDGE).contains(&z) {
        return false;
    }
    let (cx, cz) = (ax - (HALF - CORNER), (FRONT + CORNER) - z);
    if cx > 0.0 && cz > 0.0 && cx.hypot(cz) > CORNER {
        return false;
    }
    !FREE
        .iter()
        .any(|f| ax >= f[0] && ax <= f[1] && z >= f[2] && z <= f[3])
}

fn standing(seed: u64) -> Vec<Place> {
    let n = (2.0 * HALF / STEP) as i32;
    let m = ((EDGE - FRONT) / STEP) as i32;
    let mut out = Vec::new();
    for k in 0..(n + 1) * (m + 1) {
        let (i, j) = (k % (n + 1), k / (n + 1));
        let off = |c| (chance(seed, k as u64, c) - 0.5) * 2.0 * LOOSE;
        let x = (i as f32 - n as f32 / 2.0) * STEP + off(1);
        let z = FRONT + j as f32 * STEP + off(2);
        if on_floor(x, z) {
            // Facing (-sin yaw, -cos yaw) towards the stage.
            let yaw = libm::atan2f(x, -(STAGE_Z - z)) + off(3);
            out.push(Place {
                pos: [x, 0.0, z],
                yaw,
                sits: false,
            });
        }
    }
    out
}

impl Audience {
    /// The hall `seed` with `seats`: x, y (floor), z, degrees each.
    pub fn new(seed: u64, seats: &[[f32; 4]]) -> Self {
        let mut all = standing(seed);
        all.extend(seats.iter().map(|s| Place {
            pos: [s[0], s[1], s[2]],
            yaw: s[3].to_radians(),
            sits: true,
        }));
        let rank = |(i, p): &(usize, Place)| {
            let own = chance(seed, *i as u64, 4);
            if p.sits { own + SEATS_LATER } else { own }
        };
        let mut order: Vec<(usize, Place)> = all.into_iter().enumerate().collect();
        order.sort_by(|a, b| rank(a).total_cmp(&rank(b)));
        Audience {
            places: order.into_iter().map(|p| p.1).collect(),
            away: Vec::new(),
            seed,
            evening: 0,
        }
    }

    pub fn set_evening(&mut self, evening: i64) {
        self.evening = evening;
    }

    /// Leaves out whoever sits on one of the `cushions`; true if that changes anything.
    pub fn keep_free(&mut self, cushions: &[[f32; 3]]) -> bool {
        let on = |p: &Place, c: &[f32; 3]| {
            p.sits
                && (p.pos[0] - c[0]).hypot(p.pos[2] - c[2]) < SAME_SEAT
                && (0.0..SAME_FLOOR).contains(&(c[1] - p.pos[1]))
        };
        let away: Vec<usize> = if cushions.is_empty() {
            Vec::new()
        } else {
            (0..self.places.len())
                .filter(|&i| cushions.iter().any(|c| on(&self.places[i], c)))
                .collect()
        };
        let changed = away != self.away;
        self.away = away;
        changed
    }

    /// Number of the look of whoever is at place `i` this evening.
    pub fn look(&self, i: usize) -> u64 {
        mix(self.seed, self.evening as u64, i as u64) % LOOKS
    }

    /// How many are there: `fill` of at most `most`.
    pub fn count(&self, fill: f64, most: usize) -> usize {
        let whole = self.places.len().min(most);
        ((whole as f64 * fill.clamp(0.0, 1.0)).round() as usize).min(whole)
    }

    /// Of the first `count` people the at most `most` nearest to `eye`, nearest first; those
    /// in `held` are shown already.
    pub fn near(&self, count: usize, eye: [f32; 3], most: usize, held: &[usize]) -> Vec<usize> {
        let mut list: Vec<(f32, usize)> = Vec::new();
        for (i, p) in self.places[..count].iter().enumerate() {
            if self.away.contains(&i) {
                continue;
            }
            let flat = (p.pos[0] - eye[0]).hypot(p.pos[2] - eye[2]);
            let far = flat.hypot(p.pos[1] + 1.0 - eye[1]);
            let far = if held.contains(&i) { far - KEEP_M } else { far };
            if far <= NEAR_M {
                list.push((far, i));
            }
        }
        list.sort_by(|a, b| a.0.total_cmp(&b.0));
        list.truncate(most);
        list.into_iter().map(|p| p.1).collect()
    }

    /// Instance buffer of the first `count` people without those in `near`. `colors`: clothes
    /// per look. Custom data: phase of the moves, seated, how readily the arms go up, height.
    pub fn far(&self, count: usize, near: &[usize], colors: &[[f32; 4]]) -> Vec<f32> {
        let mut out = Vec::with_capacity(count.saturating_sub(near.len()) * PER_FAR);
        for (i, p) in self.places[..count].iter().enumerate() {
            if near.contains(&i) || self.away.contains(&i) {
                continue;
            }
            let (s, c) = (libm::sinf(p.yaw), libm::cosf(p.yaw));
            out.extend([c, 0.0, s, p.pos[0]]);
            out.extend([0.0, 1.0, 0.0, p.pos[1]]);
            out.extend([-s, 0.0, c, p.pos[2]]);
            let color = colors.get(self.look(i) as usize);
            out.extend(color.copied().unwrap_or([0.5, 0.5, 0.5, 1.0]));
            let own = |k| chance(self.seed, i as u64, k);
            out.extend([own(5), f32::from(u8::from(p.sits)), own(6), own(7)]);
        }
        out
    }

    /// Clip of the full figure at place `i` and the seconds it runs ahead of the clock.
    /// `energy` as in the programme, `cheer`: the band has just finished a song.
    pub fn clip(&self, i: usize, energy: f64, cheer: bool) -> (&'static str, f32) {
        let own = chance(self.seed, i as u64, 8);
        let ahead = own * 5.0;
        if self.places[i].sits {
            return ("sitzen-loop", ahead);
        }
        if cheer && energy > 0.3 {
            return ("klatschen-loop", ahead);
        }
        let calm = ["warten-loop", "reden-loop", "stehen_trinken-loop"];
        let wild = ["tanzen-loop", "tanzen_2-loop", "tanzen_3-loop"];
        let pick = (chance(self.seed, i as u64, 9) * 3.0) as usize % 3;
        if f64::from(own) < energy {
            // Everybody dances to the same beat.
            (wild[pick], 0.0)
        } else {
            (calm[pick], ahead)
        }
    }
}

/// Between two songs the audience claps: seconds of the clock.
pub fn cheers(seconds: f64) -> bool {
    seconds.rem_euclid(56.0) < 6.0
}
