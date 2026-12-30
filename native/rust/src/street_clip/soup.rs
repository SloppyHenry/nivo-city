//! Triangle list with the same winding rule as `StreetMesher.Surface.add_tri`.

use godot::prelude::*;

use super::geometry::{Tri2, is_upright, xz};

/// Lose Dreiecke (je drei Ecken, Indizes fortlaufend, UV = xz).
#[derive(Default)]
pub struct TriSoup {
    pub verts: Vec<Vector3>,
}

impl TriSoup {
    /// Adds a triangle and flips it to face up if needed (like GDScript); one standing
    /// upright stays as it is.
    pub fn add_tri(&mut self, a: Vector3, b: Vector3, c: Vector3) {
        if turn(a, b, c) < 0.0 && !is_upright(a, b, c) {
            self.verts.extend([a, c, b]);
        } else {
            self.verts.extend([a, b, c]);
        }
    }

    pub fn extend(&mut self, other: &TriSoup) {
        self.verts.extend_from_slice(&other.verts);
    }

    /// Triangles in the xz plane with their mean height (for layering), without upright ones:
    /// they cover nothing.
    pub fn tris_with_height(&self) -> impl Iterator<Item = (Tri2, f32)> + '_ {
        let all = self.verts.as_chunks::<3>().0.iter();
        let flat = all.filter(|t| !is_upright(t[0], t[1], t[2]));
        flat.map(|t| {
            let y = (f64::from(t[0].y) + f64::from(t[1].y) + f64::from(t[2].y)) / 3.0;
            ([xz(t[0]), xz(t[1]), xz(t[2])], y as f32)
        })
    }

    /// Return value for GDScript: `[verts, uvs, indices]`.
    pub fn to_godot(&self) -> VarArray {
        let uvs: PackedVector2Array = self.verts.iter().map(|v| xz(*v)).collect();
        let indices: PackedInt32Array = (0..self.verts.len() as i32).collect();
        let verts = PackedVector3Array::from(self.verts.as_slice());
        let mut out = VarArray::new();
        out.push(&verts.to_variant());
        out.push(&uvs.to_variant());
        out.push(&indices.to_variant());
        out
    }
}

/// Winding in the xz plane (like `StreetMesher.Surface.turn`, in f64).
fn turn(a: Vector3, b: Vector3, c: Vector3) -> f64 {
    let d = |p: f32, q: f32| f64::from(p) - f64::from(q);
    d(b.x, a.x) * d(c.z, a.z) - d(b.z, a.z) * d(c.x, a.x)
}
