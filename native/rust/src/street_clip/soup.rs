//! Dreiecksliste mit derselben Wicklungsregel wie `StreetMesher.Surface.add_tri`.

use godot::prelude::*;

use super::geometry::{Tri2, xz};

/// Lose Dreiecke (je drei Ecken, Indizes fortlaufend, UV = xz).
#[derive(Default)]
pub struct TriSoup {
    pub verts: Vec<Vector3>,
}

impl TriSoup {
    /// Fügt ein Dreieck ein und dreht es bei Bedarf nach oben (wie GDScript).
    pub fn add_tri(&mut self, a: Vector3, b: Vector3, c: Vector3) {
        if turn(a, b, c) < 0.0 {
            self.verts.extend([a, c, b]);
        } else {
            self.verts.extend([a, b, c]);
        }
    }

    pub fn extend(&mut self, other: &TriSoup) {
        self.verts.extend_from_slice(&other.verts);
    }

    /// Dreiecke in der xz-Ebene mit mittlerer Höhe (für die Schichtung).
    pub fn tris_with_height(&self) -> impl Iterator<Item = (Tri2, f32)> + '_ {
        self.verts.as_chunks::<3>().0.iter().map(|t| {
            let y = (f64::from(t[0].y) + f64::from(t[1].y) + f64::from(t[2].y)) / 3.0;
            ([xz(t[0]), xz(t[1]), xz(t[2])], y as f32)
        })
    }

    /// Rückgabe an GDScript: `[verts, uvs, indices]`.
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

/// Drehsinn in der xz-Ebene (wie `StreetMesher.Surface.turn`, in f64).
fn turn(a: Vector3, b: Vector3, c: Vector3) -> f64 {
    let d = |p: f32, q: f32| f64::from(p) - f64::from(q);
    d(b.x, a.x) * d(c.z, a.z) - d(b.z, a.z) * d(c.x, a.x)
}
