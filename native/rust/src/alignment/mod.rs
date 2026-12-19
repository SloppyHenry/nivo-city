//! Horizontal alignment of streets and rails: straights, circular arcs and transition
//! curves (clothoids) that join tangentially. Drawn polylines are fitted within a
//! tolerance; the curve tool builds elements directly. Sampling always includes the
//! element joints, so streets and later rails mesh from the same exact points.
//!
//! Element array for GDScript: 4 floats each (turn, len, k0, k1), see [`Element`].

mod design;
#[cfg(test)]
mod design_tests;
mod element;
mod fit;
#[cfg(test)]
mod tests;

use godot::prelude::*;

pub use design::{fillet, tangent_arc};
pub use element::{Element, Pose, end, length, sample};
pub use fit::{fit, wrap};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct AlignmentNative;

fn to_elements(a: &PackedFloat64Array) -> Vec<Element> {
    a.as_slice()
        .as_chunks::<4>()
        .0
        .iter()
        .map(|c| Element {
            turn: c[0],
            len: c[1],
            k0: c[2],
            k1: c[3],
        })
        .collect()
}

fn from_elements(els: &[Element]) -> PackedFloat64Array {
    let flat: Vec<f64> = els
        .iter()
        .flat_map(|e| [e.turn, e.len, e.k0, e.k1])
        .collect();
    PackedFloat64Array::from(flat.as_slice())
}

#[godot_api]
impl AlignmentNative {
    /// Fits `points` (xz) within `tol` m. Returns [start heading, then 4 floats per element];
    /// the start position is the first point.
    #[func]
    fn fit(points: PackedVector2Array, tol: f64) -> PackedFloat64Array {
        let pts: Vec<[f64; 2]> = points
            .as_slice()
            .iter()
            .map(|v| [v.x as f64, v.y as f64])
            .collect();
        let (start, els) = fit(&pts, tol);
        let mut out = vec![start.h];
        out.extend(from_elements(&els).as_slice());
        PackedFloat64Array::from(out.as_slice())
    }

    /// Points (xz) from (x, z) with heading `h` along `elements`, at most `step` m apart.
    #[func]
    fn sample(
        x: f64,
        z: f64,
        h: f64,
        elements: PackedFloat64Array,
        step: f64,
    ) -> PackedVector2Array {
        let els = to_elements(&elements);
        let pts: Vec<Vector2> = sample(Pose { x, z, h }, &els, step)
            .iter()
            .map(|p| Vector2::new(p.x as f32, p.z as f32))
            .collect();
        PackedVector2Array::from(pts.as_slice())
    }

    /// End pose [x, z, heading] after `elements`.
    #[func]
    fn end_pose(x: f64, z: f64, h: f64, elements: PackedFloat64Array) -> PackedFloat64Array {
        let p = end(Pose { x, z, h }, &to_elements(&elements));
        PackedFloat64Array::from(&[p.x, p.z, p.h][..])
    }

    /// Arc from (x, z) with heading `h` that keeps the heading and ends at (ex, ez):
    /// elements, empty if it would fold back.
    #[func]
    fn tangent_arc(x: f64, z: f64, h: f64, ex: f64, ez: f64) -> PackedFloat64Array {
        from_elements(&tangent_arc(Pose { x, z, h }, [ex, ez]))
    }

    /// Corner at `pi` between the straights from `a` and to `b`, rounded with the largest arc
    /// with transition curves that fits (radius at most `r_max`, 0 = no limit). Returns
    /// [start heading, radius, then 4 floats per element]; empty if impossible.
    #[func]
    fn fillet(a: Vector2, pi: Vector2, b: Vector2, r_max: f64) -> PackedFloat64Array {
        let v = |p: Vector2| [p.x as f64, p.y as f64];
        let Some((h, r, els)) = fillet(v(a), v(pi), v(b), r_max) else {
            return PackedFloat64Array::new();
        };
        let mut out = vec![h, r];
        out.extend(from_elements(&els).as_slice());
        PackedFloat64Array::from(out.as_slice())
    }
}
