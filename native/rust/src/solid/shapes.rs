//! Outline of a model at body height: its triangles are cut to a height band, drawn into a
//! fine raster from above, closed shapes are filled, and the raster is covered with boxes.
//! So a shelter keeps its open front and a stall its aisle, while a lamp becomes one circle.

/// Raster cell (m), doubled until at most [`MAX_PIECES`] boxes remain.
const CELL: f32 = 0.125;
const MAX_PIECES: usize = 24;
/// Outlines up to this size (m) become one circle: nothing to get caught on.
const ROUND: f32 = 0.7;

/// Part of an outline in model space (xz): a box, or a circle of radius `half[0]` when
/// `half[1]` is 0.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Piece {
    pub at: [f32; 2],
    pub half: [f32; 2],
}

/// Outline of the triangles `faces` between heights `lo` and `hi`, and the highest point in it.
pub fn slice(faces: &[[f32; 3]], lo: f32, hi: f32) -> (Vec<Piece>, f32) {
    let cuts: Vec<Vec<[f32; 3]>> = faces
        .as_chunks::<3>()
        .0
        .iter()
        .map(|t| clip(&clip(t, lo, 1.0), -hi, -1.0))
        .filter(|p| !p.is_empty())
        .collect();
    let (mut a, mut b, mut top) = ([f32::MAX; 2], [f32::MIN; 2], 0.0f32);
    for p in cuts.iter().flatten() {
        a = [a[0].min(p[0]), a[1].min(p[2])];
        b = [b[0].max(p[0]), b[1].max(p[2])];
        top = top.max(p[1]);
    }
    if cuts.is_empty() {
        return (Vec::new(), 0.0);
    }
    let mid = [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5];
    let half = [(b[0] - a[0]) * 0.5, (b[1] - a[1]) * 0.5];
    if half[0].max(half[1]) * 2.0 <= ROUND {
        let r = half[0].max(half[1]).max(0.03);
        return (
            vec![Piece {
                at: mid,
                half: [r, 0.0],
            }],
            top,
        );
    }
    let mut cell = CELL;
    loop {
        let pieces = cover(&cuts, a, b, cell);
        if pieces.len() <= MAX_PIECES || cell > 2.0 {
            return (pieces, top);
        }
        cell *= 2.0;
    }
}

/// Part of polygon `poly` with `sign * y >= at`.
pub(super) fn clip(poly: &[[f32; 3]], at: f32, sign: f32) -> Vec<[f32; 3]> {
    let mut out = Vec::with_capacity(poly.len() + 1);
    for i in 0..poly.len() {
        let (p, q) = (poly[i], poly[(i + 1) % poly.len()]);
        let (dp, dq) = (sign * p[1] - at, sign * q[1] - at);
        if dp >= 0.0 {
            out.push(p);
        }
        if (dp > 0.0 && dq < 0.0) || (dp < 0.0 && dq > 0.0) {
            let t = dp / (dp - dq);
            out.push([0, 1, 2].map(|k| p[k] + (q[k] - p[k]) * t));
        }
    }
    out
}

fn cover(cuts: &[Vec<[f32; 3]>], a: [f32; 2], b: [f32; 2], cell: f32) -> Vec<Piece> {
    // One free cell around, for the fill from outside.
    let n = [0, 1].map(|k| ((b[k] - a[k]) / cell).ceil().max(1.0) as usize + 2);
    let index = |x: f32, z: f32| {
        let i = (((x - a[0]) / cell) as usize).min(n[0] - 3) + 1;
        let j = (((z - a[1]) / cell) as usize).min(n[1] - 3) + 1;
        j * n[0] + i
    };
    let mut solid = vec![false; n[0] * n[1]];
    for poly in cuts {
        for i in 0..poly.len() {
            let (p, q) = (poly[i], poly[(i + 1) % poly.len()]);
            let steps = ((q[0] - p[0]).hypot(q[2] - p[2]) / (cell * 0.4))
                .ceil()
                .max(1.0);
            for s in 0..=steps as usize {
                let t = s as f32 / steps;
                solid[index(p[0] + (q[0] - p[0]) * t, p[2] + (q[2] - p[2]) * t)] = true;
            }
        }
    }
    fill(&mut solid, n);
    boxes(&mut solid, n)
        .into_iter()
        .map(|[i0, j0, i1, j1]| {
            let lo = [a[0] + (i0 - 1) as f32 * cell, a[1] + (j0 - 1) as f32 * cell];
            let hi = [
                (a[0] + i1 as f32 * cell).min(b[0]),
                (a[1] + j1 as f32 * cell).min(b[1]),
            ];
            Piece {
                at: [(lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5],
                half: [
                    ((hi[0] - lo[0]) * 0.5).max(0.02),
                    ((hi[1] - lo[1]) * 0.5).max(0.02),
                ],
            }
        })
        .collect()
}

/// Everything the outside cannot reach becomes solid.
fn fill(solid: &mut [bool], n: [usize; 2]) {
    let mut open = vec![false; solid.len()];
    let mut todo = vec![0usize];
    open[0] = true;
    while let Some(k) = todo.pop() {
        let (i, j) = (k % n[0], k / n[0]);
        let mut go = |k: usize| {
            if !open[k] && !solid[k] {
                open[k] = true;
                todo.push(k);
            }
        };
        if i > 0 {
            go(k - 1);
        }
        if i + 1 < n[0] {
            go(k + 1);
        }
        if j > 0 {
            go(k - n[0]);
        }
        if j + 1 < n[1] {
            go(k + n[0]);
        }
    }
    for (s, o) in solid.iter_mut().zip(open) {
        *s = !o;
    }
}

/// Covers the raster with boxes [i0, j0, i1, j1] (inclusive), emptying it.
fn boxes(solid: &mut [bool], n: [usize; 2]) -> Vec<[usize; 4]> {
    let mut out = Vec::new();
    for j in 0..n[1] {
        for i in 0..n[0] {
            if !solid[j * n[0] + i] {
                continue;
            }
            let mut i1 = i;
            while i1 + 1 < n[0] && solid[j * n[0] + i1 + 1] {
                i1 += 1;
            }
            let mut j1 = j;
            while j1 + 1 < n[1] && (i..=i1).all(|x| solid[(j1 + 1) * n[0] + x]) {
                j1 += 1;
            }
            for y in j..=j1 {
                solid[y * n[0] + i..=y * n[0] + i1].fill(false);
            }
            out.push([i, j, i1, j1]);
        }
    }
    out
}
