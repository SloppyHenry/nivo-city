//! Panes of the shops at street level: bright rectangles whose light falls onto the pavement.

use super::depth::{SIDES, Tri};
use super::plan::{House, Model};
use super::spots::{Kind, Spot};
use godot::prelude::*;

/// Emission strength of a shop pane (`SurfaceMerger.SHOP_ENERGY`).
const ENERGY: [f32; 2] = [0.86, 0.94];
/// Panes closer than this belong together: only a frame lies between them (m).
const FRAME: f32 = 0.2;
const DEPTH: f32 = 0.12;
/// Smaller ones shine too little to matter (m).
const LEAST: f32 = 0.35;
/// Lights a cell has room for besides lamps and signs: the widest ones win.
const MOST: usize = 6;

pub fn find(tris: &[Tri]) -> Vec<Spot> {
    let mut out: Vec<Spot> = Vec::new();
    for side in SIDES {
        let mut all: Vec<Spot> = tris
            .iter()
            .filter(|t| t.energy > ENERGY[0] && t.energy < ENERGY[1])
            .filter_map(|t| flat(side, t))
            .collect();
        while let Some((a, b)) = touching(&all) {
            let last = all.swap_remove(b);
            let s = &mut all[a];
            s.u = [s.u[0].min(last.u[0]), s.u[1].max(last.u[1])];
            s.y = [s.y[0].min(last.y[0]), s.y[1].max(last.y[1])];
            s.out = s.out.max(last.out);
        }
        out.extend(all);
    }
    out.retain(|s| s.u[1] - s.u[0] > LEAST && s.y[1] - s.y[0] > LEAST);
    out.sort_by(|a, b| (b.u[1] - b.u[0]).total_cmp(&(a.u[1] - a.u[0])));
    out.truncate(MOST);
    out
}

/// The panes of all houses: `transforms` from the foot of the wall below (x = along with the
/// length, y = height, z = out of the wall) and `sills`, the lower edges above the foot.
pub fn list(models: &[Model], houses: &[House]) -> VarDictionary {
    let mut transforms: Array<Transform3D> = Array::new();
    let mut sills = PackedFloat32Array::new();
    let v = |a: [f32; 3]| Vector3::new(a[0], a[1], a[2]);
    for house in houses {
        let basis = Basis::from_cols(v(house.axes[0]), v(house.axes[1]), v(house.axes[2]));
        let place = Transform3D::new(basis, v(house.at));
        let spots = models[house.model].spots.iter();
        for s in spots.filter(|s| s.kind == Kind::Pane) {
            let (wide, high) = (s.u[1] - s.u[0], s.y[1] - s.y[0]);
            let out = v(s.side.solid([0.0, 0.0, 1.0]));
            let local = Transform3D::new(
                Basis::from_cols(Vector3::UP.cross(out) * wide, Vector3::UP * high, out),
                v(s.side.solid([(s.u[0] + s.u[1]) * 0.5, 0.0, s.out])),
            );
            transforms.push(place * local);
            sills.push(s.y[0]);
        }
    }
    let mut all = VarDictionary::new();
    all.set("transforms", &transforms);
    all.set("sills", &sills);
    all
}

/// The rectangle around a triangle that lies in a wall of `side` and looks outward.
fn flat(side: super::depth::Side, t: &Tri) -> Option<Spot> {
    let q = t.p.map(|p| side.flat(p));
    let range = |k: usize| {
        let v = q.map(|c| c[k]);
        [v[0].min(v[1]).min(v[2]), v[0].max(v[1]).max(v[2])]
    };
    let (u, y, out) = (range(0), range(1), range(2));
    let other = side.solid([0.0, 0.0, 1.0]);
    let [a, b, c] = t.p;
    let edge = |p: [f32; 3]| [p[0] - a[0], p[1] - a[1], p[2] - a[2]];
    let (e, f) = (edge(b), edge(c));
    // Godot winds its triangles clockwise.
    let n = [
        f[1] * e[2] - f[2] * e[1],
        f[2] * e[0] - f[0] * e[2],
        f[0] * e[1] - f[1] * e[0],
    ];
    let ahead = n[0] * other[0] + n[1] * other[1] + n[2] * other[2];
    (out[1] - out[0] < 0.02 && ahead > 0.0).then_some(Spot {
        kind: Kind::Pane,
        side,
        u,
        y,
        out: out[1],
    })
}

fn touching(all: &[Spot]) -> Option<(usize, usize)> {
    let near = |a: [f32; 2], b: [f32; 2]| a[0] < b[1] + FRAME && b[0] < a[1] + FRAME;
    (0..all.len()).find_map(|i| {
        (i + 1..all.len())
            .find(|&k| {
                let (a, b) = (&all[i], &all[k]);
                near(a.u, b.u) && near(a.y, b.y) && (a.out - b.out).abs() < DEPTH
            })
            .map(|k| (i, k))
    })
}

#[cfg(test)]
mod tests {
    use super::super::depth::Side;
    use super::*;

    /// Two triangles of a pane in the front (−z), seen from the street.
    fn pane(x0: f32, x1: f32, energy: f32) -> [Tri; 2] {
        let p = |x: f32, y: f32| [x, y, -4.0];
        let (a, b, c, d) = (p(x0, 0.5), p(x1, 0.5), p(x1, 2.5), p(x0, 2.5));
        [
            Tri {
                p: [a, b, c],
                energy,
            },
            Tri {
                p: [a, c, d],
                energy,
            },
        ]
    }

    #[test]
    fn panes_of_one_window_become_one() {
        let mut tris = Vec::new();
        tris.extend(pane(0.0, 1.0, 0.9));
        tris.extend(pane(1.1, 2.0, 0.9));
        tris.extend(pane(4.0, 5.0, 0.9));
        tris.extend(pane(6.0, 9.0, 0.5));
        let found = find(&tris);
        assert_eq!(found.len(), 2);
        assert!(found.iter().all(|s| s.side == Side::Front));
        assert_eq!((found[0].u, found[0].y), ([0.0, 2.0], [0.5, 2.5]));
        assert!((found[0].out - 4.0).abs() < 1e-5);
    }
}
