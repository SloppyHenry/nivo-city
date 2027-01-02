//! People and the player's car: whoever sees it coming jumps aside (after a moment to react,
//! a few do not look at all), whoever is hit is thrown, lies knocked out for a while, gets up
//! and walks back to their way. While any of this runs the person's brain rests and
//! [`Hit::at`] is where they are shown.
//!
//! Bodies stay out of buildings ([`Walls`]): a jump aside ends at the facade (or goes to the
//! open side), a thrown body bounces off a wall and slides down it, and whoever comes to rest
//! next to one sits slumped against it instead of lying flat. Throw, spin, time out and the
//! dazed first steps differ a little from person to person.

use super::crowd::Crowd;
use super::crowd_dodge::{self, pick, target, way};
use super::crowd_social;
use super::crowd_visits;
use super::crowd_water::{self, Wet};
use super::walls::Walls;

/// Half width and half length of the car plus the room a person takes (m).
pub const REACH: [f32; 2] = [1.2, 2.3];
/// From this speed (m/s) a touch knocks a person out; below it they only step aside.
pub const KO_SPEED: f32 = 3.5;
/// From this speed (m/s) people take the car for a threat.
const THREAT_SPEED: f32 = 3.0;
/// They watch this far ahead of the car: metres plus seconds of driving.
const THREAT_AHEAD: (f32, f32) = (3.0, 0.9);
const THREAT_SIDE: f32 = 1.6;
/// An AI car brakes for people ([`super::traffic_people`]); it is only a threat if it
/// would need more than this (m/s²) to stop before them, and only within this range (m).
const AI_BRAKE: f32 = 4.5;
const AI_NEAR: f32 = 25.0;
/// Time to react (s): from, plus up to; and the share that does not look at all.
const REACT: (f32, f32) = (0.08, 0.32);
const OBLIVIOUS: f32 = 0.12;
/// How far from the car's path a jump ends at least (m); its shape: [`super::crowd_dodge`].
const JUMP_CLEAR: f32 = 2.2;
/// A jump shorter than this (m) on one side goes to the other side if there is more room.
const JUMP_MIN: f32 = 1.0;
/// Seconds lying on the ground (the middle; each person 65 % to 135 %) and to get up.
pub const KO_TIME: f32 = 7.0;
pub const RISE_TIME: f32 = 0.9;
/// Ways of getting up ([`Hit::rise`]): sit up and over the knees, push up from the wall,
/// or sit dazed with a hand at the head first. Seconds each takes (each person 85 % to 115 %).
pub const RISE_KNEES: u8 = 1;
pub const RISE_WALL: u8 = 2;
pub const RISE_DAZED: u8 = 3;
const RISE_TIMES: [f32; 3] = [1.7, 1.5, 3.0];
/// Share of the knocked out who get up dazed; their first steps stay unsteady this long (s).
const DAZED_SHARE: f32 = 0.4;
const DAZED_LONG: f32 = 4.5;
/// Seconds to go from upright to flat in the air.
const FALL_TIME: f32 = 0.3;
const GRAVITY: f32 = 14.0;
/// Sliding on the ground (m/s²) and the spin dying away there (1/s).
const FRICTION: f32 = 9.0;
const SPIN_DAMP: f32 = 4.0;
const MAX_THROW: f32 = 10.0;
/// A landing faster than this (m/s down) bounces once, keeping this share.
const BOUNCE_FROM: f32 = 3.5;
const BOUNCE_KEEP: f32 = 0.3;
/// Length of someone lying flat, feet to head (m).
const LYING: f32 = 1.6;
/// Radius of a body against walls (m).
pub const BODY: f32 = 0.3;
/// Share of the speed into a wall that comes back, and of the speed along it that stays.
const WALL_BOUNCE: f32 = 0.2;
const WALL_SCRAPE: f32 = 0.55;
/// Whoever comes to rest this close to a wall (m) sits against it; distance of the hips
/// from the wall then, and the slump (share of flat) of the upper body.
const LEAN_REACH: f32 = 1.1;
const LEAN_GAP: f32 = 0.32;
const LEAN_TILT: f32 = 0.14;
/// How fast the body settles against the wall (m/s) and between lying and sitting (1/s).
const SETTLE: f32 = 1.6;
const TILT_RATE: f32 = 2.2;
/// Speed of the walk back to the own way (m/s), and how slow the first, dazed steps are.
const BACK_SPEED: f32 = 1.4;
const DAZED: f32 = 0.5;
const DAZED_TIME: f32 = 2.5;

/// The player's car this step (xz, m/s).
#[derive(Clone, Copy, Debug)]
pub struct Car {
    pub at: [f32; 2],
    pub yaw: f32,
    pub vel: [f32; 2],
}

#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Phase {
    #[default]
    Free,
    /// Has seen the car, has not moved yet (seconds until they do).
    Alert(f32),
    /// Jumping aside and catching their breath (seconds since the take-off).
    Dodge(f32),
    /// Thrown or lying (seconds since the hit).
    Out(f32),
    /// Getting up (seconds since).
    Rise(f32),
    /// Walking back to where their way goes on.
    Back,
    /// Fallen into the water, until they are ashore again ([`super::crowd_water`]).
    Water,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Hit {
    pub phase: Phase,
    /// Where the person is shown (xz) while [`Hit::holds`].
    pub at: [f32; 2],
    from: [f32; 2],
    pub(super) to: [f32; 2],
    /// Way of jumping aside ([`super::crowd_dodge`]), pace of it, jumps so far.
    pub style: u8,
    tempo: f32,
    pub(super) dodges: u8,
    /// Facing they turn to while jumping (rad).
    turn: f32,
    /// Blows taken so far (count) and how worn out they are ([`super::crowd_fight`]).
    pub(super) hits: u8,
    pub(super) hurt: f32,
    /// A player caused this (not an AI car).
    pub blame: bool,
    vel: [f32; 2],
    vy: f32,
    spin: f32,
    /// Seconds this person stays down.
    down: f32,
    /// Seconds walking back so far (dazed at first).
    back: f32,
    /// Way of getting up ([`RISE_KNEES`] …), this person's pace for it and whether dazed.
    rise_kind: u8,
    pace: f32,
    dazed: bool,
    /// Outward normal of the wall the person sits against.
    pub lean: Option<[f32; 2]>,
    /// Height above the ground (m).
    pub lift: f32,
    /// 0 upright, 1 flat on the back.
    pub tilt: f32,
    /// Facing while the hit lasts (rad).
    pub yaw: f32,
    /// In the water and on the way back from it.
    pub wet: Wet,
}

impl Hit {
    /// The hit decides where the person is; the brain rests.
    pub fn holds(&self) -> bool {
        !matches!(self.phase, Phase::Free | Phase::Alert(_))
    }

    /// Code for the display: 0 nothing, 1 jumping aside, 2 knocked out, 3 up again,
    /// 4 in the water.
    pub fn code(&self) -> u8 {
        match self.phase {
            Phase::Free | Phase::Alert(_) => 0,
            Phase::Dodge(_) => 1,
            Phase::Out(_) => 2,
            Phase::Rise(_) | Phase::Back => 3,
            Phase::Water => 4,
        }
    }

    /// Lies at least a moment longer (waiting for the ambulance).
    pub fn stay_down(&mut self) {
        if let Phase::Out(t) = self.phase {
            self.down = self.down.max(t + 1.0);
        }
    }

    /// Points along the body of someone shown at `at`: lying flat it reaches from the feet
    /// backwards, otherwise just the spot.
    pub fn body(&self, at: [f32; 2]) -> Vec<[f32; 2]> {
        if self.tilt < 0.5 || !matches!(self.phase, Phase::Out(_) | Phase::Rise(_)) {
            return vec![at];
        }
        let back = [-self.yaw.sin(), -self.yaw.cos()];
        [0.0, 0.5 * LYING, LYING]
            .map(|l| [at[0] + back[0] * l, at[1] + back[1] * l])
            .into()
    }

    /// Sitting on the ground: against a wall, or for a while when getting up.
    pub fn sits(&self) -> bool {
        match self.phase {
            Phase::Out(_) => self.lean.is_some(),
            Phase::Rise(_) => {
                let (kind, k) = self.rise();
                match kind {
                    RISE_WALL => k < 0.55,
                    RISE_KNEES => (0.2..0.45).contains(&k),
                    _ => (0.15..0.7).contains(&k),
                }
            }
            _ => false,
        }
    }

    /// Way of getting up and how far along (0..1); (0, 0) when not getting up.
    pub fn rise(&self) -> (u8, f32) {
        match self.phase {
            Phase::Rise(t) => (self.rise_kind, (t / self.rise_time()).min(1.0)),
            _ => (0, 0.0),
        }
    }

    fn rise_time(&self) -> f32 {
        let i = (self.rise_kind.max(1) - 1) as usize;
        RISE_TIMES[i.min(2)] * self.pace.max(0.5)
    }

    /// 1 right after getting up dazed, fading to 0 over the first unsteady steps.
    pub fn daze(&self) -> f32 {
        if self.phase != Phase::Back {
            return 0.0;
        }
        let long = if self.dazed { DAZED_LONG } else { DAZED_TIME };
        (1.0 - self.back / long).max(0.0)
    }

    /// Jump from `from` towards `to`; with walls in the way only as far as there is room,
    /// or to the other side of `from` when that has more.
    pub(super) fn jump(&mut self, from: [f32; 2], to: [f32; 2], style: u8, walls: &Walls) {
        let d = [to[0] - from[0], to[1] - from[1]];
        let room = |t: [f32; 2]| walls.reach(from, t, BODY) * len(d);
        let mut to = to;
        let mut got = room(to);
        if got < JUMP_MIN {
            let other = [from[0] - d[0], from[1] - d[1]];
            let there = room(other);
            if there > got {
                (to, got) = (other, there);
            }
        }
        let k = if len(d) > 1e-5 { got / len(d) } else { 1.0 };
        let to = [
            from[0] + (to[0] - from[0]) * k,
            from[1] + (to[1] - from[1]) * k,
        ];
        let to = walls.push_out(to, BODY).at;
        self.phase = Phase::Dodge(0.0);
        self.style = style;
        self.dodges = self.dodges.wrapping_add(1);
        self.tempo = 0.85 + 0.35 * chance(self.dodges as i64, (from[0] * 97.0) as i64 as u64);
        (self.at, self.from, self.to) = (from, from, to);
        let go = [to[0] - from[0], to[1] - from[1]];
        self.turn = if len(go) < 0.05 {
            self.yaw
        } else if super::crowd_dodge::way(style).faces {
            (-go[0]).atan2(-go[1])
        } else {
            go[0].atan2(go[1])
        };
    }

    /// Knocked down by a blow with velocity `vel` (xz, m/s): falls on the back, away from it.
    pub(super) fn floor(&mut self, id: i64, from: [f32; 2], vel: [f32; 2]) {
        let car = Car {
            at: from,
            yaw: vel[0].atan2(vel[1]),
            vel,
        };
        let side = if chance(id, 10) < 0.5 { -1.0 } else { 1.0 };
        self.knock(id, from, &car, side);
        self.vel = vel;
        self.vy = 1.4;
    }

    fn knock(&mut self, id: i64, from: [f32; 2], car: &Car, side: f32) {
        let speed = len(car.vel);
        let perp = [car.vel[1] / speed, -car.vel[0] / speed];
        // Each body flies a little differently: more along, more aside, higher or flatter.
        let along = 0.42 + 0.16 * chance(id, 4);
        let aside = (0.08 + 0.14 * chance(id, 5)) * side;
        let mut v = [
            car.vel[0] * along + perp[0] * aside * speed,
            car.vel[1] * along + perp[1] * aside * speed,
        ];
        let l = len(v);
        if l > MAX_THROW {
            v = [v[0] / l * MAX_THROW, v[1] / l * MAX_THROW];
        }
        self.phase = Phase::Out(0.0);
        self.at = from;
        self.vel = v;
        self.vy = ((0.8 + 0.4 * chance(id, 6)) * (1.0 + speed * 0.15)).min(4.8);
        self.spin = side * speed * (0.15 + 0.2 * chance(id, 7));
        self.down = KO_TIME * (0.65 + 0.7 * chance(id, 3));
        self.dazed = chance(id, 8) < DAZED_SHARE;
        self.pace = 0.85 + 0.3 * chance(id, 9);
        self.lean = None;
        self.back = 0.0;
        // Facing the car, so they fall on their back away from it.
        self.yaw = (-car.vel[0]).atan2(-car.vel[1]);
    }

    /// Flight, bounce and slide of a thrown body.
    fn fly(&mut self, dt: f32, walls: &Walls) {
        let to = [self.at[0] + self.vel[0] * dt, self.at[1] + self.vel[1] * dt];
        let m = walls.slide(self.at, to, BODY);
        self.at = m.at;
        if let Some(n) = m.wall {
            let into = self.vel[0] * n[0] + self.vel[1] * n[1];
            if into < 0.0 {
                // Off the wall a little, scraping along it, and down it if in the air.
                let t = [self.vel[0] - into * n[0], self.vel[1] - into * n[1]];
                self.vel = [
                    t[0] * WALL_SCRAPE - into * WALL_BOUNCE * n[0],
                    t[1] * WALL_SCRAPE - into * WALL_BOUNCE * n[1],
                ];
                self.vy = self.vy.min(0.0);
                self.spin *= 0.4;
            }
        }
        self.yaw += self.spin * dt;
        if self.lift > 0.0 || self.vy > 0.0 {
            self.vy -= GRAVITY * dt;
            self.lift = (self.lift + self.vy * dt).max(0.0);
            if self.lift <= 0.0 {
                if self.vy < -BOUNCE_FROM {
                    self.vy = -self.vy * BOUNCE_KEEP;
                    self.vel = [self.vel[0] * 0.7, self.vel[1] * 0.7];
                } else {
                    self.vy = 0.0;
                }
            }
            return;
        }
        self.spin *= (-SPIN_DAMP * dt).exp();
        let speed = len(self.vel);
        let left = (speed - FRICTION * dt).max(0.0);
        let k = if speed > 1e-5 { left / speed } else { 0.0 };
        self.vel = [self.vel[0] * k, self.vel[1] * k];
    }

    /// At rest on the ground: next to a wall the person ends up sitting against it.
    fn settle(&mut self, dt: f32, walls: &Walls) {
        if self.lift > 0.0 || len(self.vel) > 0.4 {
            return;
        }
        if self.lean.is_none() {
            self.lean = walls
                .nearest(self.at, LEAN_REACH)
                .filter(|&(_, d)| d >= 0.0)
                .map(|(n, _)| n);
        }
        let Some(n) = self.lean else {
            return;
        };
        // Back to the wall, slid up against it.
        self.yaw = turn_to(self.yaw, n[0].atan2(n[1]), 5.0 * dt);
        if let Some((n, d)) = walls.nearest(self.at, LEAN_REACH) {
            let step = (d - LEAN_GAP).clamp(-SETTLE * dt, SETTLE * dt);
            self.at = [self.at[0] - n[0] * step, self.at[1] - n[1] * step];
        }
    }

    /// One step of a running hit; `home` is where the person's way goes on.
    fn advance(&mut self, dt: f32, home: [f32; 2], walls: &Walls) {
        match self.phase {
            Phase::Free | Phase::Alert(_) | Phase::Water => {}
            Phase::Dodge(t) => {
                let t = t + dt;
                let way = super::crowd_dodge::way(self.style);
                let time = way.time * self.tempo;
                let k = (t / time).min(1.0);
                let e = 1.0 - (1.0 - k) * (1.0 - k);
                self.at = [
                    self.from[0] + (self.to[0] - self.from[0]) * e,
                    self.from[1] + (self.to[1] - self.from[1]) * e,
                ];
                let arc = (k * way.hops * std::f32::consts::PI).sin().abs();
                self.lift = if k < 1.0 { arc * way.height } else { 0.0 };
                self.yaw = turn_to(self.yaw, self.turn, 12.0 * dt);
                self.phase = if t > time + way.breath * self.tempo {
                    self.back = DAZED_LONG;
                    Phase::Back
                } else {
                    Phase::Dodge(t)
                };
            }
            Phase::Out(t) => {
                let t = t + dt;
                self.fly(dt, walls);
                self.settle(dt, walls);
                // Tipping over in the air; sitting up again against a wall.
                self.tilt = if self.lean.is_some() {
                    move_toward(self.tilt, LEAN_TILT, TILT_RATE * dt)
                } else {
                    move_toward(self.tilt, 1.0, dt / FALL_TIME)
                };
                self.phase = if t > self.down.max(1.0) {
                    self.rise_kind = if self.lean.is_some() {
                        RISE_WALL
                    } else if self.dazed {
                        RISE_DAZED
                    } else {
                        RISE_KNEES
                    };
                    Phase::Rise(0.0)
                } else {
                    Phase::Out(t)
                };
            }
            Phase::Rise(t) => {
                let t = t + dt;
                let k = (t / self.rise_time()).min(1.0);
                if t <= dt {
                    self.from[0] = self.tilt;
                }
                self.tilt = self.from[0] * (1.0 - k * k * (3.0 - 2.0 * k));
                self.phase = if k >= 1.0 {
                    self.back = 0.0;
                    self.lean = None;
                    Phase::Back
                } else {
                    Phase::Rise(t)
                };
            }
            Phase::Back => {
                self.back += dt;
                let d = [home[0] - self.at[0], home[1] - self.at[1]];
                let l = len(d);
                let step = self.back_speed() * dt;
                (self.lift, self.tilt) = (0.0, 0.0);
                if l <= step {
                    self.at = home;
                    self.phase = Phase::Free;
                } else {
                    let to = [self.at[0] + d[0] / l * step, self.at[1] + d[1] / l * step];
                    self.at = walls.slide(self.at, to, BODY).at;
                    self.yaw = turn_to(self.yaw, d[0].atan2(d[1]), 6.0 * dt);
                }
            }
        }
    }

    /// Held by a railing at `at`: no further, only down.
    pub(super) fn stop_at(&mut self, at: [f32; 2]) {
        (self.at, self.to) = (at, at);
        self.vel = [0.0; 2];
        self.vy = self.vy.min(0.0);
    }

    /// Falls into the water with the speed of the throw or jump; returns the speed upwards.
    pub(super) fn fall_in(&mut self) -> f32 {
        let mut vy = 0.0;
        match self.phase {
            Phase::Out(_) => vy = self.vy,
            Phase::Dodge(_) => {
                let time = super::crowd_dodge::way(self.style).time * self.tempo;
                let d = [self.to[0] - self.from[0], self.to[1] - self.from[1]];
                self.vel = [d[0] / time * 0.5, d[1] / time * 0.5];
            }
            _ => self.vel = [BACK_SPEED * self.yaw.sin(), BACK_SPEED * self.yaw.cos()],
        }
        self.phase = Phase::Water;
        (self.lean, self.vy, self.spin) = (None, 0.0, 0.0);
        vy
    }

    /// Where the throw takes the body in `dt`; `slow` keeps a share of that speed.
    pub(super) fn ahead(&self, dt: f32) -> [f32; 2] {
        [self.at[0] + self.vel[0] * dt, self.at[1] + self.vel[1] * dt]
    }

    pub(super) fn slow(&mut self, keep: f32) {
        self.vel = [self.vel[0] * keep, self.vel[1] * keep];
    }

    pub(super) fn turn_toward(&mut self, yaw: f32, step: f32) {
        self.yaw = turn_to(self.yaw, yaw, step);
    }

    /// Start of the climb out of the water: where and how high.
    pub(super) fn set_from(&mut self, at: [f32; 2], y: f32) {
        (self.from, self.to) = (at, [y, 0.0]);
    }

    pub(super) fn start(&self) -> ([f32; 2], f32) {
        (self.from, self.to[0])
    }

    /// On land again: back to the own way, unsteady at first.
    pub(super) fn go_back(&mut self) {
        self.phase = Phase::Back;
        (self.back, self.dazed, self.tilt) = (0.0, false, 0.0);
    }

    /// Walking speed back to the way: slow and unsteady at first after a knock-out.
    fn back_speed(&self) -> f32 {
        let long = if self.dazed { DAZED_LONG } else { DAZED_TIME };
        let k = (self.back / long).min(1.0);
        BACK_SPEED * (DAZED + (1.0 - DAZED) * k)
    }
}

fn len(v: [f32; 2]) -> f32 {
    (v[0] * v[0] + v[1] * v[1]).sqrt()
}

fn move_toward(a: f32, b: f32, step: f32) -> f32 {
    if (b - a).abs() <= step {
        b
    } else {
        a + step * (b - a).signum()
    }
}

/// `yaw` turned towards `goal` by at most `step` (rad), the short way round.
fn turn_to(yaw: f32, goal: f32, step: f32) -> f32 {
    use std::f32::consts::{PI, TAU};
    let d = (goal - yaw + PI).rem_euclid(TAU) - PI;
    yaw + d.clamp(-step, step)
}

/// A fixed number in 0..1 per person and purpose (keeps the shared random generator untouched).
pub(super) fn chance(id: i64, salt: u64) -> f32 {
    let mut x = (id as u64)
        .wrapping_add(salt)
        .wrapping_mul(0x9E3779B97F4A7C15);
    x ^= x >> 29;
    x = x.wrapping_mul(0xBF58476D1CE4E5B9);
    x ^= x >> 32;
    (x & 0xFFFF) as f32 / 65536.0
}

/// What the car means for one person shown at `p`.
/// `ai`: an AI car, which never knocks anyone out (it shoves them aside) and is only a
/// threat if it cannot stop in time.
fn meet(h: &mut Hit, id: i64, p: [f32; 2], car: &Car, dt: f32, walls: &Walls, ai: bool) -> bool {
    if matches!(h.phase, Phase::Out(_) | Phase::Rise(_) | Phase::Water) {
        return false;
    }
    let rel = [p[0] - car.at[0], p[1] - car.at[1]];
    let f = [car.yaw.sin(), car.yaw.cos()];
    let (along, lat) = (rel[0] * f[0] + rel[1] * f[1], rel[0] * f[1] - rel[1] * f[0]);
    let speed = len(car.vel);
    let side = if lat < 0.0 { -1.0 } else { 1.0 };
    let in_air = matches!(h.phase, Phase::Dodge(_)) && h.lift > 0.25;
    let out = |least: f32, way: f32| (least + way - lat.abs()).max(0.4) * side;
    if along.abs() < REACH[1] && lat.abs() < REACH[0] && !in_air {
        if speed >= KO_SPEED && !ai {
            h.knock(id, p, car, side);
            h.blame = true;
            return true;
        }
        if speed > 0.3 && !matches!(h.phase, Phase::Dodge(_)) {
            let style = if speed < THREAT_SPEED {
                super::crowd_dodge::BACK
            } else {
                super::crowd_dodge::HOP
            };
            h.blame = !ai;
            let to = target(id, h.dodges, p, f, out(REACH[0], 0.5));
            h.jump(p, to, style, walls);
        }
        return false;
    }
    if h.holds() && h.phase != Phase::Back {
        return false;
    }
    // Ahead means ahead of the movement, also when reversing.
    let dir = if car.vel[0] * f[0] + car.vel[1] * f[1] < 0.0 {
        -1.0
    } else {
        1.0
    };
    let ahead = along * dir;
    let stops = ai && speed * speed / (2.0 * (ahead - REACH[1]).max(0.1)) < AI_BRAKE;
    let threat = speed > THREAT_SPEED
        && ahead > 0.0
        && ahead < THREAT_AHEAD.0 + speed * THREAT_AHEAD.1
        && lat.abs() < THREAT_SIDE
        && !stops;
    let left = (ahead - REACH[1]) / speed.max(0.1);
    let aside = |h: &mut Hit| {
        let style = pick(id, h.dodges, left);
        let to = target(id, h.dodges, p, f, out(JUMP_CLEAR, way(style).far));
        h.blame = !ai;
        h.jump(p, to, style, walls);
    };
    match h.phase {
        Phase::Alert(_) if !threat => h.phase = Phase::Free,
        Phase::Alert(wait) if wait <= dt => {
            aside(h);
        }
        Phase::Alert(wait) => h.phase = Phase::Alert(wait - dt),
        Phase::Free | Phase::Back if threat => {
            let wait = if chance(id, 1) < OBLIVIOUS {
                f32::INFINITY
            } else {
                REACT.0 + REACT.1 * chance(id, 2)
            };
            if h.phase == Phase::Free {
                h.phase = Phase::Alert(wait);
            } else if wait.is_finite() {
                aside(h);
            }
        }
        _ => {}
    }
    false
}

fn near(a: [f32; 2], b: [f32; 2]) -> bool {
    let d = [a[0] - b[0], a[1] - b[1]];
    d[0] * d[0] + d[1] * d[1] < AI_NEAR * AI_NEAR
}

/// One step for everyone who is computed; runs before the brains.
pub fn step(c: &mut Crowd, delta: f64, run: &[bool]) {
    let dt = delta as f32;
    for (i, &awake) in run.iter().enumerate().take(c.walkers.len()) {
        let w = &c.walkers[i];
        if w.parked || w.mood.rides() || !(awake || w.hit.holds()) {
            continue;
        }
        let mut h = w.hit;
        let was = h.holds();
        let o = crowd_social::offset(c, i);
        let p = if was {
            h.at
        } else {
            [w.pos[0] + o[0], w.pos[1] + o[1]]
        };
        let home = w.pos;
        if !was {
            h.yaw = w.yaw;
        }
        if h.phase == Phase::Water {
            crowd_water::step(c, i, &mut h, dt);
        } else {
            h.advance(dt, home, &c.walls);
            if was {
                crowd_water::enter(c, i, &mut h, p);
                crowd_water::walk_ashore(c, i, &mut h, dt);
            }
        }
        let begun = h.dodges;
        let inside = crowd_visits::pose(c, i).0 == super::crowd_places::Pose::Inside;
        let id = c.walkers[i].id;
        if let Some(car) = c.car.filter(|_| !inside) {
            if meet(&mut h, id, p, &car, dt, &c.walls, false) {
                c.knocked += 1;
            }
            if h.dodges != begun {
                crowd_dodge::keep(&mut h, &c.way, &c.graph, &car, &c.walls);
            }
        }
        if !inside {
            for car in c.traffic.iter().filter(|t| near(t.at, p)) {
                let begun = h.dodges;
                meet(&mut h, id, p, car, dt, &c.walls, true);
                if h.dodges != begun {
                    crowd_dodge::keep(&mut h, &c.way, &c.graph, car, &c.walls);
                }
            }
        }
        if h.holds() && !was {
            crowd_visits::cancel(c, i);
            super::crowd_chat::cancel(c, i);
        }
        let w = &mut c.walkers[i];
        w.hit = h;
        if h.holds() {
            w.moved = match h.phase {
                Phase::Back => h.back_speed() * dt,
                Phase::Water if h.wet.moves => (h.at[0] - p[0]).hypot(h.at[1] - p[1]),
                _ => 0.0,
            };
            w.updated = true;
        }
    }
}

#[cfg(test)]
#[path = "crowd_hit_ai_tests.rs"]
mod ai_tests;

#[cfg(test)]
mod tests {
    use super::super::crowd::{Crowd, Graph};
    use super::super::rng::GodotRng;
    use super::*;

    /// One person standing at the origin of a long straight sidewalk.
    fn crowd(id: i64) -> Crowd {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [200.0, 0.0]],
            neighbors: vec![vec![1], vec![0]],
            crossings: Default::default(),
            sidewalk_y: 0.15,
        };
        let mut c = Crowd::new(graph, GodotRng::new(7));
        c.add(id, 0.0, 0);
        c.walkers[0].pos = [0.0, 0.0];
        c
    }

    fn someone(oblivious: bool) -> Crowd {
        let id = (0..)
            .find(|&id| (chance(id, 1) < OBLIVIOUS) == oblivious)
            .unwrap();
        crowd(id)
    }

    /// Drives the car up the z axis from `from` for `seconds`; returns the phases seen.
    fn drive(c: &mut Crowd, from: f32, speed: f32, seconds: f32) -> Vec<u8> {
        let dt = 1.0 / 60.0;
        let mut seen = Vec::new();
        for k in 0..(seconds * 60.0) as usize {
            c.car = Some(Car {
                at: [0.0, from + speed * dt * k as f32],
                yaw: 0.0,
                vel: [0.0, speed],
            });
            step(c, dt as f64, &[true]);
            seen.push(c.walkers[0].hit.code());
        }
        seen
    }

    #[test]
    fn jumps_aside_when_there_is_time() {
        let mut c = someone(false);
        let seen = drive(&mut c, -14.0, 9.0, 2.0);
        assert!(seen.contains(&1));
        assert!(!seen.contains(&2));
        assert!(c.walkers[0].hit.at[0].abs() > REACH[0]);
    }

    #[test]
    fn whoever_does_not_look_is_knocked_out() {
        let mut c = someone(true);
        let seen = drive(&mut c, -14.0, 15.0, 1.5);
        assert!(seen.contains(&2));
        assert_eq!(c.knocked, 1);
    }

    #[test]
    fn no_time_to_react() {
        let mut c = someone(false);
        let seen = drive(&mut c, -3.0, 20.0, 0.5);
        assert!(seen.contains(&2));
    }

    #[test]
    fn a_crawling_car_only_moves_people_aside() {
        let mut c = someone(false);
        let seen = drive(&mut c, -4.0, 2.0, 2.0);
        assert!(seen.contains(&1));
        assert!(!seen.contains(&2));
    }

    #[test]
    fn lies_flat_then_gets_up_and_walks_back() {
        let mut c = someone(false);
        drive(&mut c, -2.5, 15.0, 0.1);
        c.car = None;
        let dt = 1.0 / 30.0;
        for _ in 0..90 {
            step(&mut c, dt, &[true]);
        }
        let h = c.walkers[0].hit;
        assert_eq!((h.code(), h.tilt, h.lift), (2, 1.0, 0.0));
        assert!(h.at[1] > 1.0, "thrown: {:?}", h.at);
        for _ in 0..30 * 30 {
            step(&mut c, dt, &[true]);
        }
        assert_eq!(c.walkers[0].hit.phase, Phase::Free);
    }

    #[test]
    fn the_brain_rests_while_knocked_out() {
        let mut c = someone(false);
        c.walkers[0].speed = 1.3;
        drive(&mut c, -2.5, 15.0, 0.1);
        c.car = None;
        let before = c.walkers[0].pos;
        for _ in 0..60 {
            c.step(1.0 / 30.0, &[]);
        }
        assert_eq!(c.walkers[0].pos, before);
    }

    /// A house whose facade runs along x = `x` (building on the +x side).
    fn wall_at(c: &mut Crowd, x: f32) {
        c.walls
            .add(&[[x, -50.0], [x + 10.0, -50.0], [x + 10.0, 50.0], [x, 50.0]]);
    }

    /// Drives up the z axis offset to the left, so the body is thrown towards +x.
    fn ram_sideways(c: &mut Crowd) {
        let dt = 1.0 / 60.0;
        for k in 0..6 {
            c.car = Some(Car {
                at: [-0.9, -2.5 + 15.0 * dt * k as f32],
                yaw: 0.0,
                vel: [3.0, 15.0],
            });
            step(c, dt as f64, &[true]);
        }
        c.car = None;
    }

    #[test]
    fn thrown_against_a_house_ends_sitting_at_its_wall() {
        let mut c = someone(false);
        wall_at(&mut c, 1.5);
        ram_sideways(&mut c);
        for _ in 0..60 * 4 {
            step(&mut c, 1.0 / 60.0, &[true]);
            let h = c.walkers[0].hit;
            assert!(h.at[0] <= 1.5 - BODY + 0.01, "in the house: {:?}", h.at);
        }
        let h = c.walkers[0].hit;
        assert_eq!(h.code(), 2);
        assert!(h.sits(), "{h:?}");
        assert!((h.tilt - LEAN_TILT).abs() < 0.01);
        // Back to the wall: facing away from it (-x).
        assert!(h.yaw.sin() < -0.9, "yaw {}", h.yaw);
        assert!((1.5 - h.at[0] - LEAN_GAP).abs() < 0.05, "{:?}", h.at);
    }

    #[test]
    fn nobody_ever_ends_inside_a_house() {
        for id in 0..40 {
            let mut c = crowd(id);
            wall_at(&mut c, 2.0);
            drive(&mut c, -14.0, 14.0, 1.5);
            c.car = None;
            for _ in 0..60 * 15 {
                step(&mut c, 1.0 / 60.0, &[true]);
                assert!(c.walkers[0].hit.at[0] <= 2.0 - BODY + 0.01, "id {id}");
            }
        }
    }

    #[test]
    fn jumps_to_the_open_side_next_to_a_wall() {
        let mut c = someone(false);
        // Standing 0.6 m left of a facade on the right; the car comes from behind-left.
        c.walkers[0].pos = [0.0, 0.0];
        wall_at(&mut c, 0.6);
        let dt = 1.0 / 60.0;
        for k in 0..120 {
            c.car = Some(Car {
                at: [0.2, -14.0 + 9.0 * dt * k as f32],
                yaw: 0.0,
                vel: [0.0, 9.0],
            });
            step(&mut c, dt as f64, &[true]);
            assert!(c.walkers[0].hit.at[0] <= 0.6 - BODY + 0.01);
        }
        assert!(c.walkers[0].hit.at[0] < -1.0, "{:?}", c.walkers[0].hit.at);
    }

    #[test]
    fn gets_up_in_its_own_way() {
        let mut kinds = Vec::new();
        for id in 0..30 {
            let mut c = crowd(id);
            drive(&mut c, -2.5, 15.0, 0.1);
            c.car = None;
            let mut seen = (0, false);
            for _ in 0..60 * 14 {
                step(&mut c, 1.0 / 60.0, &[true]);
                let (kind, k) = c.walkers[0].hit.rise();
                if kind > 0 {
                    seen.0 = kind;
                    seen.1 |= k > 0.99;
                }
            }
            assert!(seen.1, "id {id} never finished getting up");
            kinds.push(seen.0);
        }
        assert!(kinds.contains(&RISE_KNEES) && kinds.contains(&RISE_DAZED));
    }

    #[test]
    fn whoever_sits_at_a_wall_pushes_up_from_it() {
        let mut c = someone(false);
        wall_at(&mut c, 1.5);
        ram_sideways(&mut c);
        for _ in 0..60 * 12 {
            step(&mut c, 1.0 / 60.0, &[true]);
            let (kind, _) = c.walkers[0].hit.rise();
            if kind > 0 {
                assert_eq!(kind, RISE_WALL);
                return;
            }
        }
        panic!("never got up");
    }
}
