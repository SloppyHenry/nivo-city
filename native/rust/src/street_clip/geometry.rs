//! Kleine 2D-Helfer: Überlappungstest, Höhe auf Dreiecksebene, Umwandlungen.
//!
//! Rechenweg und Genauigkeit folgen GDScript: Vektoren in f32, Skalare in f64.

use godot::prelude::*;

/// Dreieck in der xz-Ebene.
pub type Tri2 = [Vector2; 3];

/// Mindest-Eindringtiefe (m), ab der zwei Dreiecke als überlappend gelten.
const EPS: f64 = 0.01;
/// Flächen-Schwelle (doppelte Fläche), unter der ein Dreieck entartet ist.
pub const MIN_AREA2: f64 = 4e-4;

pub fn xz(v: Vector3) -> Vector2 {
    Vector2::new(v.x, v.z)
}

/// Doppelte Fläche (Betrag) des Dreiecks a-b-c.
pub fn area2(a: Vector2, b: Vector2, c: Vector2) -> f64 {
    f64::from((b - a).cross(c - a)).abs()
}

/// Liest ein GDScript-Array aus `PackedVector2Array(3)`.
pub fn triangles_from(arr: &VarArray) -> Vec<Tri2> {
    arr.iter_shared()
        .map(|v| {
            let p = v.to::<PackedVector2Array>();
            let s = p.as_slice();
            [s[0], s[1], s[2]]
        })
        .collect()
}

/// Echte Überlappung zweier Dreiecke (Trennachsen-Test, Berührung zählt nicht).
pub fn overlap(p: &Tri2, q: &Tri2) -> bool {
    for poly in [p, q] {
        for k in 0..3 {
            let e = poly[(k + 1) % 3] - poly[k];
            if f64::from(e.length_squared()) < 1e-12 {
                continue;
            }
            let axis = e.orthogonal().normalized();
            let (p_lo, p_hi) = project(p, axis);
            let (q_lo, q_hi) = project(q, axis);
            if p_hi <= q_lo + EPS || q_hi <= p_lo + EPS {
                return false;
            }
        }
    }
    true
}

fn project(tri: &Tri2, axis: Vector2) -> (f64, f64) {
    tri.iter()
        .fold((f64::INFINITY, f64::NEG_INFINITY), |(lo, hi), v| {
            let d = f64::from(v.dot(axis));
            (lo.min(d), hi.max(d))
        })
}

/// Punkt `p` auf die Ebene des Dreiecks a-b-c heben (baryzentrisch).
pub fn lift(p: Vector2, a: Vector3, b: Vector3, c: Vector3) -> Vector3 {
    let pa = xz(a);
    let v0 = xz(b) - pa;
    let v1 = xz(c) - pa;
    let v2 = p - pa;
    let den = f64::from(v0.cross(v1));
    if den.abs() < 1e-12 {
        return Vector3::new(p.x, a.y, p.y);
    }
    let wb = f64::from(v2.cross(v1)) / den;
    let wc = f64::from(v0.cross(v2)) / den;
    let (ay, by, cy) = (f64::from(a.y), f64::from(b.y), f64::from(c.y));
    Vector3::new(p.x, (ay + (by - ay) * wb + (cy - ay) * wc) as f32, p.y)
}
