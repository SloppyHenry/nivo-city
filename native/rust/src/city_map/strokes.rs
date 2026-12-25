//! Lines as triangles whose width can grow on screen: every corner keeps its place on the axis
//! and its offset to the edge, so a shader holds a least width in pixels at any scale.

use super::fill;
use crate::plan_geo::P;

/// Corners of a round end or bend.
const ROUND: usize = 6;
/// Bends sharper than this (cosine) get a round corner instead of a mitre.
const SHARP: f32 = 0.5;

/// Shift to the north of everything pushed while it is set: houses with their height.
#[derive(Clone, Copy, Default)]
pub struct Lift {
    /// South edge of the house; from there its depth shrinks by the share `squeeze`.
    pub south: f32,
    pub squeeze: f32,
    pub up: f32,
    /// 1: only shows once the houses have grown.
    pub fade: f32,
}

/// Triangles ready for an `ArrayMesh`.
#[derive(Default)]
pub struct Mesh {
    pub points: Vec<P>,
    pub edge: Vec<P>,
    pub colors: Vec<[f32; 4]>,
    pub scale: Vec<f32>,
    pub index: Vec<i32>,
    pub lift: Lift,
}

/// How a line is drawn.
pub struct Pen {
    pub half: f32,
    pub min_px: f32,
    pub from_ppm: f32,
    pub color: [f32; 4],
}

impl Mesh {
    fn push(&mut self, p: P, edge: P, pen: &Pen) -> i32 {
        self.points.push(p);
        self.edge.push(edge);
        self.colors.push(pen.color);
        let least = if pen.half > 0.0 {
            pen.min_px * 0.5 / pen.half
        } else {
            0.0
        };
        let l = self.lift;
        let shift = (l.south - p[1]) * l.squeeze - l.up;
        self.scale.extend([least, pen.from_ppm, shift, l.fade]);
        self.points.len() as i32 - 1
    }

    /// One line; `round` closes its ends with half circles.
    pub fn line(&mut self, raw: &[P], pen: &Pen, round: bool) {
        let mut l: Vec<P> = Vec::with_capacity(raw.len());
        for p in raw {
            if l.last().is_none_or(|q| dist(*q, *p) > 0.05) {
                l.push(*p);
            }
        }
        if l.len() < 2 || pen.half <= 0.0 {
            return;
        }
        let dirs: Vec<P> = l.windows(2).map(|w| unit(w[0], w[1])).collect();
        let h = pen.half;
        let mut from = self.pair(l[0], side(dirs[0], h), pen);
        for i in 1..l.len() {
            let a = dirs[i - 1];
            let Some(&b) = dirs.get(i) else {
                let to = self.pair(l[i], side(a, h), pen);
                self.quad(from, to);
                break;
            };
            let cos = a[0] * b[0] + a[1] * b[1];
            if cos >= SHARP {
                let m = unit([0.0, 0.0], [a[0] + b[0], a[1] + b[1]]);
                let grow = h / (m[0] * a[0] + m[1] * a[1]);
                let to = self.pair(l[i], side(m, grow), pen);
                self.quad(from, to);
                from = to;
            } else {
                let to = self.pair(l[i], side(a, h), pen);
                self.quad(from, to);
                self.fan(l[i], 0.0, std::f32::consts::TAU, ROUND * 2, pen);
                from = self.pair(l[i], side(b, h), pen);
            }
        }
        if round {
            let (a, b) = (dirs[0], dirs[dirs.len() - 1]);
            let half_turn = std::f32::consts::PI;
            let start = a[1].atan2(a[0]) + half_turn * 0.5;
            self.fan(l[0], start, half_turn, ROUND, pen);
            let end = b[1].atan2(b[0]) - half_turn * 0.5;
            self.fan(l[l.len() - 1], end, half_turn, ROUND, pen);
        }
    }

    pub fn area(&mut self, ring: &[P], color: [f32; 4], from_ppm: f32) {
        let pen = flat(color, from_ppm);
        let base = self.points.len() as i32;
        let tris = fill::triangles(ring);
        if tris.is_empty() {
            return;
        }
        for p in ring {
            self.push(*p, [0.0, 0.0], &pen);
        }
        self.index.extend(tris.iter().map(|i| base + *i as i32));
    }

    /// Upright wall from `a` to `b`, between the heights `span` above the foot.
    pub fn wall(&mut self, a: P, b: P, foot: Lift, span: [f32; 2], color: [f32; 4]) {
        let pen = flat(color, 0.0);
        let mut row = |up: f32| {
            self.lift = Lift { up, ..foot };
            let i = self.push(a, [0.0, 0.0], &pen);
            self.push(b, [0.0, 0.0], &pen);
            i
        };
        let (low, high) = (row(span[0]), row(span[1]));
        self.quad(low, high);
        self.lift = Lift::default();
    }

    pub fn dot(&mut self, at: P, radius: f32, from_ppm: f32, color: [f32; 4]) {
        let pen = Pen {
            half: radius,
            min_px: 0.0,
            from_ppm,
            color,
        };
        self.fan(at, 0.0, std::f32::consts::TAU, 8, &pen);
    }

    fn pair(&mut self, p: P, edge: P, pen: &Pen) -> i32 {
        let i = self.push(p, edge, pen);
        self.push(p, [-edge[0], -edge[1]], pen);
        i
    }

    fn quad(&mut self, a: i32, b: i32) {
        self.index.extend([a, a + 1, b, a + 1, b + 1, b]);
    }

    fn fan(&mut self, at: P, start: f32, turn: f32, steps: usize, pen: &Pen) {
        let mid = self.push(at, [0.0, 0.0], pen);
        for i in 0..=steps {
            let w = start + turn * i as f32 / steps as f32;
            let k = self.push(at, [w.cos() * pen.half, w.sin() * pen.half], pen);
            if i > 0 {
                self.index.extend([mid, k - 1, k]);
            }
        }
    }
}

fn flat(color: [f32; 4], from_ppm: f32) -> Pen {
    Pen {
        half: 0.0,
        min_px: 0.0,
        from_ppm,
        color,
    }
}

/// `line` cut into pieces of `dash` m with gaps as long; whole for `dash` ≤ 0.
pub fn dashes(line: &[P], dash: f32) -> Vec<Vec<P>> {
    if dash <= 0.0 || line.len() < 2 {
        return vec![line.to_vec()];
    }
    let mut out = Vec::new();
    let mut part = vec![line[0]];
    let (mut left, mut on) = (dash, true);
    for w in line.windows(2) {
        let (mut a, len) = (w[0], dist(w[0], w[1]));
        let d = unit(w[0], w[1]);
        let mut rest = len;
        while rest >= left {
            a = [a[0] + d[0] * left, a[1] + d[1] * left];
            rest -= left;
            left = dash;
            if on {
                part.push(a);
                out.push(std::mem::take(&mut part));
            } else {
                part = vec![a];
            }
            on = !on;
        }
        left -= rest;
        if on {
            part.push(w[1]);
        }
    }
    if on && part.len() > 1 {
        out.push(part);
    }
    out
}

pub fn dist(a: P, b: P) -> f32 {
    (b[0] - a[0]).hypot(b[1] - a[1])
}

pub fn unit(a: P, b: P) -> P {
    let l = dist(a, b).max(1e-6);
    [(b[0] - a[0]) / l, (b[1] - a[1]) / l]
}

fn side(d: P, by: f32) -> P {
    [-d[1] * by, d[0] * by]
}
