//! Crossings of a new street with existing ones and their height gap (`StreetKind.MIN_GAP`
//! decides: grade-separated crossing or junction).

/// One crossing: station on the new line, place, height of both streets, other line.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Crossing {
    pub s: f32,
    pub x: f32,
    pub z: f32,
    pub y_new: f32,
    pub y_other: f32,
    pub other: usize,
}

/// All proper crossings of `line` with `others` (points x, y, z), by station.
pub fn crossings(line: &[[f32; 3]], others: &[Vec<[f32; 3]>]) -> Vec<Crossing> {
    let mut out = Vec::new();
    let mut acc = 0.0;
    for w in line.windows(2) {
        let (a, b) = (w[0], w[1]);
        let len = ((b[0] - a[0]).powi(2) + (b[2] - a[2]).powi(2)).sqrt();
        for (k, o) in others.iter().enumerate() {
            for v in o.windows(2) {
                if let Some((t, u)) = hit(a, b, v[0], v[1]) {
                    out.push(Crossing {
                        s: acc + t * len,
                        x: a[0] + (b[0] - a[0]) * t,
                        z: a[2] + (b[2] - a[2]) * t,
                        y_new: a[1] + (b[1] - a[1]) * t,
                        y_other: v[0][1] + (v[1][1] - v[0][1]) * u,
                        other: k,
                    });
                }
            }
        }
        acc += len;
    }
    out.sort_by(|p, q| p.s.total_cmp(&q.s));
    out
}

/// Proper crossing of a–b with p–q in xz (both strictly inside): (t, u).
fn hit(a: [f32; 3], b: [f32; 3], p: [f32; 3], q: [f32; 3]) -> Option<(f32, f32)> {
    let r = [b[0] - a[0], b[2] - a[2]];
    let s = [q[0] - p[0], q[2] - p[2]];
    let den = r[0] * s[1] - r[1] * s[0];
    if den.abs() < 1e-9 {
        return None;
    }
    let ap = [p[0] - a[0], p[2] - a[2]];
    let t = (ap[0] * s[1] - ap[1] * s[0]) / den;
    let u = (ap[0] * r[1] - ap[1] * r[0]) / den;
    let inside = |v: f32| v > 1e-4 && v < 1.0 - 1e-4;
    (inside(t) && inside(u)).then_some((t, u))
}
