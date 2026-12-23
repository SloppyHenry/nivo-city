//! The show as finished instance buffers (Godot `MultiMesh`): moving parts of the lamps, light
//! cones, laser beams, the spots where they land, and a few real lights.

use std::collections::BTreeMap;

use super::beat;
use super::desk::Desk;
use super::lamp::{self, FIELDS, Now, PALETTE, State, WHITE};
use super::rig::{Basis, Hall, Kind, Lamp, Rig, Vec3, dot};
use super::scene::{self, Scene};

/// Beams of one laser.
pub const RAYS: usize = 9;
/// Half the widest fan of a laser (rad).
const FAN: f32 = 0.75;
/// Lasers point this far from straight up towards the room; the rest goes over the heads.
const LASER_TILT: f32 = 0.85;
/// No laser beam falls more steeply than this (y of its direction).
const LASER_FALL: f32 = 0.02;
/// Height of a CO2 jet (m).
const JET_M: f32 = 3.2;
const LENS_R: f32 = 0.09;
/// Real lights hang this far in front of the spot they light (m).
const LIGHT_OFF: f32 = 1.4;

#[derive(Default)]
pub struct Frame {
    /// 12 numbers per instance (transform).
    pub yokes: BTreeMap<Kind, Vec<f32>>,
    pub heads: BTreeMap<Kind, Vec<f32>>,
    /// 20 numbers each from here: transform, color, custom.
    pub lenses: BTreeMap<Kind, Vec<f32>>,
    pub cones: Vec<f32>,
    pub lasers: Vec<f32>,
    pub spots: Vec<f32>,
    /// 7 numbers per light: position, color, brightness.
    pub lights: Vec<f32>,
}

pub fn mul(b: &Basis, v: Vec3) -> Vec3 {
    std::array::from_fn(|i| b[0][i] * v[0] + b[1][i] * v[1] + b[2][i] * v[2])
}

fn add(a: Vec3, b: Vec3, k: f32) -> Vec3 {
    std::array::from_fn(|i| a[i] + b[i] * k)
}

fn scale(a: Vec3, k: f32) -> Vec3 {
    a.map(|v| v * k)
}

fn cross(a: Vec3, b: Vec3) -> Vec3 {
    std::array::from_fn(|i| {
        let (j, k) = ((i + 1) % 3, (i + 2) % 3);
        a[j] * b[k] - a[k] * b[j]
    })
}

fn unit(a: Vec3) -> Vec3 {
    scale(a, 1.0 / dot(a, a).sqrt().max(1e-6))
}

fn turned(b: &Basis, pan: f32) -> Basis {
    let (s, c) = pan.sin_cos();
    [mul(b, [c, 0.0, -s]), b[1], mul(b, [s, 0.0, c])]
}

fn tilted(b: &Basis, tilt: f32) -> Basis {
    let (s, c) = tilt.sin_cos();
    [b[0], mul(b, [0.0, c, s]), mul(b, [0.0, -s, c])]
}

/// Appends a transform the way a `MultiMesh` buffer wants it: three rows of four.
pub fn push(out: &mut Vec<f32>, b: &Basis, at: Vec3) {
    for i in 0..3 {
        out.extend([b[0][i], b[1][i], b[2][i], at[i]]);
    }
}

fn push_lit(out: &mut Vec<f32>, b: &Basis, at: Vec3, color: Vec3, alpha: f32, custom: [f32; 4]) {
    push(out, b, at);
    out.extend([color[0], color[1], color[2], alpha]);
    out.extend(custom);
}

/// Where a ray from inside `h` meets its walls: distance and inward normal.
pub fn hit(h: &Hall, from: Vec3, dir: Vec3) -> (f32, Vec3) {
    let mut best = (60.0, [0.0, 1.0, 0.0]);
    for i in 0..3 {
        if dir[i].abs() < 1e-5 {
            continue;
        }
        let wall = if dir[i] > 0.0 { h.max[i] } else { h.min[i] };
        let far = ((wall - from[i]) / dir[i]).max(0.0);
        if far < best.0 {
            let mut n = [0.0; 3];
            n[i] = -dir[i].signum();
            best = (far, n);
        }
    }
    best
}

/// Three fields per number with eight steps each: exact even where the renderer keeps
/// instance data as half floats.
pub fn pack(fields: &[f32; FIELDS]) -> [f32; 4] {
    std::array::from_fn(|i| {
        let step = |k: usize| (fields[i * 3 + k].clamp(0.0, 1.0) * 7.0).round();
        step(0) + 8.0 * step(1) + 64.0 * step(2)
    })
}

struct Painter<'a> {
    rig: &'a Rig,
    now: Now<'a>,
    palette: &'a [Vec3; PALETTE],
    out: Frame,
}

/// The rig at `pos_ms` of the track `title`; an empty title is a dark room.
pub fn paint(
    rig: &Rig,
    palette: &[Vec3; PALETTE],
    desk: &Desk,
    title: &str,
    pos_ms: i64,
    gentle: bool,
) -> (Scene, Frame) {
    let moment = beat::at(title, pos_ms);
    let cue = scene::cue(title, rig.seed, &moment, desk);
    let mut p = Painter {
        rig,
        now: Now {
            moment,
            cue,
            desk,
            gentle,
        },
        palette,
        out: Frame::default(),
    };
    for l in &rig.lamps {
        let mut s = lamp::state(l, &p.now);
        if title.is_empty() {
            s.bright = 0.0;
        }
        p.lamp(l, &s);
    }
    (cue.scene, p.out)
}

impl Painter<'_> {
    fn color(&self, s: &State) -> Vec3 {
        let [a, b] = self.now.cue.colors.map(|c| self.palette[c]);
        let mixed: Vec3 = std::array::from_fn(|i| a[i] + (b[i] - a[i]) * s.mix.clamp(0.0, 1.0));
        std::array::from_fn(|i| mixed[i] + (self.palette[WHITE][i] - mixed[i]) * s.white)
    }

    fn lamp(&mut self, l: &Lamp, s: &State) {
        let joints = self.rig.joints_of(l.kind);
        let tilt = match l.kind {
            Kind::Laser => l.inward * (LASER_TILT + s.tilt * 0.3),
            k if k.is_head() => s.tilt,
            _ => l.inward * s.tilt,
        };
        let yoke = turned(&l.basis, s.pan);
        let mut at = add(l.pos, l.basis[1], joints.buegel);
        if l.kind.is_head() {
            push(self.out.yokes.entry(l.kind).or_default(), &yoke, at);
        }
        at = add(at, l.basis[1], joints.kopf);
        // Lamps without a yoke only tilt; their light still turns a little.
        let head = tilted(if l.kind.is_head() { &yoke } else { &l.basis }, tilt);
        let lens = add(at, head[1], joints.linse);
        if joints.linse > 0.0 {
            push(self.out.heads.entry(l.kind).or_default(), &head, at);
            self.lens(l, s, &head, lens);
        }
        if l.kind == Kind::Laser {
            self.laser(s, &tilted(&yoke, tilt), lens);
        } else if l.kind.has_cone() {
            self.cone(l, s, &head, lens, joints.strahl_grad);
        }
    }

    fn lens(&mut self, l: &Lamp, s: &State, b: &Basis, at: Vec3) {
        let mut shown = *s;
        if l.kind == Kind::Laser {
            shown.mix = 0.0;
        }
        let fields = if l.kind == Kind::LedBar {
            s.fields
        } else {
            [1.0; FIELDS]
        };
        let color = self.color(&shown);
        let list = self.out.lenses.entry(l.kind).or_default();
        push_lit(list, b, at, color, s.bright, pack(&fields));
    }

    fn cone(&mut self, l: &Lamp, s: &State, b: &Basis, at: Vec3, angle: f32) {
        let dir = b[1];
        let color = self.color(s);
        let (mut far, normal) = hit(&self.rig.hall, at, dir);
        let mut half = (angle.max(2.0) * 0.5).to_radians().tan();
        if l.kind == Kind::Co2 {
            far = far.min(JET_M * s.bright.max(0.01));
            half = 0.16;
        }
        let r = LENS_R + far * half;
        let on = if s.bright > 0.004 { 1.0 } else { 0.0 };
        let body = [
            scale(b[0], r * on),
            scale(dir, far * on),
            scale(b[2], r * on),
        ];
        let gain = match l.kind {
            Kind::Beam => 1.0,
            Kind::Spot => 0.55,
            Kind::Wash => 0.22,
            _ => 0.4,
        };
        let custom = [LENS_R / r, far, 0.0, 0.0];
        push_lit(
            &mut self.out.cones,
            &body,
            at,
            color,
            s.bright * gain,
            custom,
        );
        if l.kind == Kind::Co2 {
            return;
        }
        let end = add(at, dir, far);
        self.spot(end, dir, normal, r, color, s.bright * 0.5);
        if l.kind == Kind::Wash {
            self.light(add(end, normal, LIGHT_OFF), color, s.bright);
        }
    }

    /// The soft disc where a beam meets floor or wall, stretched the flatter it falls.
    fn spot(&mut self, at: Vec3, dir: Vec3, n: Vec3, r: f32, color: Vec3, bright: f32) {
        let on = if bright > 0.004 { 1.0 } else { 0.0 };
        let fall = -dot(dir, n);
        let side = cross(n, dir);
        let side = if dot(side, side) < 1e-4 {
            cross(n, [0.36, 0.48, 0.8])
        } else {
            side
        };
        let side = unit(side);
        let along = cross(side, n);
        let b = [
            scale(side, r * on),
            scale(n, on),
            scale(along, r / fall.max(0.35) * on),
        ];
        push_lit(
            &mut self.out.spots,
            &b,
            add(at, n, 0.03),
            color,
            bright,
            [0.0; 4],
        );
    }

    fn laser(&mut self, s: &State, b: &Basis, at: Vec3) {
        let color = self.color(&State { mix: 0.0, ..*s });
        let on = if s.bright > 0.004 { 1.0 } else { 0.0 };
        for k in 0..RAYS {
            let a = (k as f32 / (RAYS - 1) as f32 * 2.0 - 1.0) * FAN * s.mix;
            let mut dir = mul(b, [a.sin(), a.cos(), 0.0]);
            dir[1] = dir[1].max(-LASER_FALL);
            let dir = unit(dir);
            let (far, n) = hit(&self.rig.hall, at, dir);
            let x = unit(cross(dir, [0.31, 0.2, 0.93]));
            let body = [scale(x, on), scale(dir, far * on), scale(cross(x, dir), on)];
            push_lit(
                &mut self.out.lasers,
                &body,
                at,
                color,
                s.bright,
                [0.0, far, 0.0, 0.0],
            );
            self.spot(add(at, dir, far), dir, n, 0.09, color, s.bright);
        }
    }

    fn light(&mut self, at: Vec3, color: Vec3, bright: f32) {
        let mut color = scale(color, bright);
        if self.now.cue.scene == Scene::Strobo {
            color = add(color, self.palette[WHITE], self.now.flash() * 0.6);
        }
        let most = color.iter().fold(0.0f32, |m, &c| m.max(c));
        self.out.lights.extend(at);
        self.out.lights.extend(scale(color, 1.0 / most.max(1e-3)));
        self.out.lights.push(most);
    }
}
